#!/usr/bin/env bash
#
# create-issue.sh
# Creates a GitHub issue to track an AMI build run.
# Emits `issue_number` to $GITHUB_OUTPUT for downstream jobs.
#
# Required env:
#   GH_TOKEN        - token with issues:write
#   GH_REPO         - owner/repo
#   RUN_URL         - link back to this workflow run
#   TRIGGER_REASON  - why this build was started
#
set -euo pipefail

TITLE="AMI Update - AL2023 latest"
DATE_UTC="$(date -u '+%Y-%m-%d %H:%M UTC')"

BODY=$(cat <<EOF
## :package: Automated AMI Build

**Target:** Amazon Linux 2023 (latest)
**Started:** ${DATE_UTC}
**Trigger:** ${TRIGGER_REASON}
**Workflow run:** ${RUN_URL}

### Pipeline status
- [ ] Resolve latest AL2023 source AMI
- [ ] Build custom AMI (Packer)
- [ ] Patch + harden base image
- [ ] Run validation tests
- [ ] Open PR with updated AMI tags/docs

---
_This issue is updated automatically as the build progresses._
EOF
)

# Create the issue and capture its URL, then parse the number from the URL.
ISSUE_URL=$(gh issue create \
  --repo "${GH_REPO}" \
  --title "${TITLE}" \
  --body "${BODY}" \
  --label "ami-build,automation")

ISSUE_NUMBER="${ISSUE_URL##*/}"

echo "Created issue #${ISSUE_NUMBER}: ${ISSUE_URL}"
echo "issue_number=${ISSUE_NUMBER}" >> "${GITHUB_OUTPUT}"
