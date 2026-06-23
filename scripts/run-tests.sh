#!/usr/bin/env bash
#
# run-tests.sh
# Launches a throwaway instance from the freshly built AMI, waits for it to
# pass EC2 status checks, runs validation via SSM, then tears it down.
#
# Required env:
#   AMI_ID          - AMI to test
# Optional env:
#   AWS_REGION      - default us-east-1
#   TEST_INSTANCE_TYPE
#   TEST_SUBNET_ID  - if running in a specific VPC
#
# Emits to $GITHUB_OUTPUT:
#   test_status     - success | failure
#
set -euo pipefail

: "${AWS_REGION:=us-east-1}"
: "${TEST_INSTANCE_TYPE:=t3.micro}"

INSTANCE_ID=""

cleanup() {
  if [[ -n "${INSTANCE_ID}" ]]; then
    echo "Terminating test instance ${INSTANCE_ID}..."
    aws ec2 terminate-instances --region "${AWS_REGION}" \
      --instance-ids "${INSTANCE_ID}" >/dev/null || true
    aws ec2 wait instance-terminated --region "${AWS_REGION}" \
      --instance-ids "${INSTANCE_ID}" || true
  fi
}
trap cleanup EXIT

fail() {
  echo "::error::$1"
  echo "test_status=failure" >> "${GITHUB_OUTPUT}"
  exit 1
}

[[ "${AMI_ID:-}" == ami-* ]] || fail "No valid AMI_ID supplied for testing"

# --- 1. Launch the test instance -------------------------------------------
echo "Launching test instance from ${AMI_ID}..."
RUN_ARGS=(--region "${AWS_REGION}"
          --image-id "${AMI_ID}"
          --instance-type "${TEST_INSTANCE_TYPE}"
          --count 1
          --iam-instance-profile Name=ec2-ssm-test-profile
          --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=ami-validation},{Key=ephemeral,Value=true}]")
[[ -n "${TEST_SUBNET_ID:-}" ]] && RUN_ARGS+=(--subnet-id "${TEST_SUBNET_ID}")

INSTANCE_ID=$(aws ec2 run-instances "${RUN_ARGS[@]}" \
  --query 'Instances[0].InstanceId' --output text)
echo "Instance: ${INSTANCE_ID}"

# --- 2. Wait for status checks ---------------------------------------------
echo "Waiting for instance to be running + status OK..."
aws ec2 wait instance-running --region "${AWS_REGION}" --instance-ids "${INSTANCE_ID}"
aws ec2 wait instance-status-ok --region "${AWS_REGION}" --instance-ids "${INSTANCE_ID}" \
  || fail "Instance failed EC2 status checks"

# Give SSM agent a moment to register.
sleep 30

# --- 3. Run validation checks via SSM --------------------------------------
echo "Running validation suite via SSM..."
CMD_ID=$(aws ssm send-command \
  --region "${AWS_REGION}" \
  --instance-ids "${INSTANCE_ID}" \
  --document-name "AWS-RunShellScript" \
  --comment "AMI validation" \
  --parameters commands='[
    "set -e",
    "echo === OS release ===",
    "grep -q \"Amazon Linux 2023\" /etc/os-release",
    "echo === cloud-init OK ===",
    "cloud-init status --wait || true",
    "echo === required packages ===",
    "command -v aws",
    "command -v jq",
    "echo === custom hardening marker ===",
    "test -f /etc/custom-base/version",
    "echo === all checks passed ==="
  ]' \
  --query 'Command.CommandId' --output text)

# Poll for completion.
for _ in $(seq 1 30); do
  STATUS=$(aws ssm get-command-invocation \
    --region "${AWS_REGION}" \
    --command-id "${CMD_ID}" \
    --instance-id "${INSTANCE_ID}" \
    --query 'Status' --output text 2>/dev/null || echo "Pending")
  case "${STATUS}" in
    Success) echo "Validation passed."; echo "test_status=success" >> "${GITHUB_OUTPUT}"; exit 0 ;;
    Failed|Cancelled|TimedOut) 
      aws ssm get-command-invocation --region "${AWS_REGION}" \
        --command-id "${CMD_ID}" --instance-id "${INSTANCE_ID}" \
        --query 'StandardErrorContent' --output text || true
      fail "Validation command ${STATUS}" ;;
    *) sleep 10 ;;
  esac
done

fail "Validation timed out"
