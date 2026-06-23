#!/usr/bin/env bash
#
# build-ami.sh
# Resolves the latest AL2023 base AMI, runs Packer to build a patched
# custom image, and extracts the resulting AMI id from the manifest.
#
# Emits to $GITHUB_OUTPUT:
#   source_ami    - the AL2023 base AMI used
#   ami_id        - the newly built custom AMI
#   build_status  - success | failure
#
set -euo pipefail

MANIFEST="packer/manifest.json"
: "${AWS_REGION:=us-east-1}"
: "${AMI_NAME_PREFIX:=custom-al2023}"

fail() {
  echo "::error::$1"
  echo "build_status=failure" >> "${GITHUB_OUTPUT}"
  exit 1
}

# --- 1. Resolve the latest AL2023 x86_64 AMI from the public SSM parameter ---
echo "Resolving latest AL2023 AMI..."
SOURCE_AMI=$(aws ssm get-parameters \
  --region "${AWS_REGION}" \
  --names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameters[0].Value' \
  --output text)

[[ "${SOURCE_AMI}" == ami-* ]] || fail "Could not resolve AL2023 source AMI (got: ${SOURCE_AMI})"
echo "Source AMI: ${SOURCE_AMI}"
echo "source_ami=${SOURCE_AMI}" >> "${GITHUB_OUTPUT}"

# --- 2. Build with Packer ---------------------------------------------------
echo "Initializing Packer..."
packer init packer/

echo "Validating Packer template..."
packer validate \
  -var "source_ami=${SOURCE_AMI}" \
  -var "region=${AWS_REGION}" \
  -var "ami_name_prefix=${AMI_NAME_PREFIX}" \
  packer/

echo "Building AMI..."
rm -f "${MANIFEST}"
if ! packer build \
  -color=false \
  -var "source_ami=${SOURCE_AMI}" \
  -var "region=${AWS_REGION}" \
  -var "ami_name_prefix=${AMI_NAME_PREFIX}" \
  packer/; then
  fail "Packer build failed"
fi

# --- 3. Extract the new AMI id from the Packer manifest ---------------------
[[ -f "${MANIFEST}" ]] || fail "Packer manifest not found at ${MANIFEST}"

# manifest artifact_id looks like "us-east-1:ami-0abc123..."
AMI_ID=$(jq -r '.builds[-1].artifact_id' "${MANIFEST}" | cut -d':' -f2)
[[ "${AMI_ID}" == ami-* ]] || fail "Could not parse AMI id from manifest"

echo "Built AMI: ${AMI_ID}"
echo "ami_id=${AMI_ID}" >> "${GITHUB_OUTPUT}"
echo "build_status=success" >> "${GITHUB_OUTPUT}"
