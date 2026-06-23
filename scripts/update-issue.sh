#!/usr/bin/env bash
#
# update-issue.sh
# Posts a status comment to the tracking issue. Behavior is driven by $PHASE.
#
# Required env:
#   GH_TOKEN, GH_REPO, ISSUE_NUMBER, PHASE
# Phase-specific env:
#   building : (none extra)
#   results  : AMI_ID, SOURCE_AMI, BUILD_STATUS, TEST_STATUS, RUN_URL
#
set -euo pipefail

: "${PHASE:?PHASE is required}"
: "${ISSUE_NUMBER:?ISSUE_NUMBER is required}"

emoji() { [[ "$1" == "success" ]] && echo ":white_check_mark:" || echo ":x:"; }

case "${PHASE}" in
  building)
    COMMENT=":hammer_and_wrench: **Build started** — resolving latest AL2023 base and running Packer..."
    ;;

  results)
    BUILD_EMOJI=$(emoji "${BUILD_STATUS:-failure}")
    if [[ "${BUILD_STATUS:-}" == "success" ]]; then
      TEST_EMOJI=$(emoji "${TEST_STATUS:-failure}")
      TEST_LINE="${TEST_EMOJI} **Tests:** ${TEST_STATUS:-skipped}"
    else
      TEST_LINE=":fast_forward: **Tests:** skipped (build failed)"
    fi

    COMMENT=$(cat <<EOF
### Build results

${BUILD_EMOJI} **Build:** ${BUILD_STATUS:-failure}
${TEST_LINE}

| Field | Value |
|-------|-------|
| Source AMI | \`${SOURCE_AMI:-n/a}\` |
| New AMI | \`${AMI_ID:-n/a}\` |
| Region | \`${AWS_REGION:-us-east-1}\` |

[View full run](${RUN_URL:-#})
EOF
)
    ;;

  *)
    echo "Unknown PHASE: ${PHASE}" >&2
    exit 1
    ;;
esac

gh issue comment "${ISSUE_NUMBER}" --repo "${GH_REPO}" --body "${COMMENT}"
echo "Updated issue #${ISSUE_NUMBER} (phase=${PHASE})"
