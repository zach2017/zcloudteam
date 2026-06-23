#!/usr/bin/env bash
#
# create-pr.sh
# Updates the AMI config + docs with the new AMI id, opens a PR linked to the
# tracking issue, and merges it (squash) once tests have already passed.
#
# Required env:
#   GH_TOKEN, GH_REPO, BASE_BRANCH, AMI_ID, SOURCE_AMI,
#   ISSUE_NUMBER, AMI_CONFIG_FILE
# Optional env:
#   AUTO_MERGE      - "true" (default) merges immediately; "false" leaves
#                     the PR open for manual approval.
#
set -euo pipefail

: "${AMI_ID:?AMI_ID is required}"
: "${AMI_CONFIG_FILE:?AMI_CONFIG_FILE is required}"
: "${AUTO_MERGE:=true}"

DATE_UTC="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
BRANCH="ami-update/al2023-${AMI_ID}"

git config user.name  "github-actions[bot]"
git config user.email "github-actions[bot]@users.noreply.github.com"
git checkout -b "${BRANCH}"

# --- 1. Update the AMI config JSON -----------------------------------------
TMP="$(mktemp)"
jq --arg ami "${AMI_ID}" \
   --arg src "${SOURCE_AMI:-unknown}" \
   --arg ts "${DATE_UTC}" \
   '.ami_id = $ami
    | .source_ami = $src
    | .updated_at = $ts
    | .os = "al2023"' \
   "${AMI_CONFIG_FILE}" > "${TMP}"
mv "${TMP}" "${AMI_CONFIG_FILE}"

# --- 2. Refresh the AMI table in the README --------------------------------
if [[ -f README.md ]]; then
  sed -i -E "s|(\| *AL2023 *\| *)\`ami-[a-z0-9]+\`|\1\`${AMI_ID}\`|" README.md || true
fi

git add "${AMI_CONFIG_FILE}" README.md 2>/dev/null || git add "${AMI_CONFIG_FILE}"
git commit -m "chore(ami): update AL2023 AMI to ${AMI_ID}

Source AMI: ${SOURCE_AMI:-unknown}
Built and validated automatically. Closes #${ISSUE_NUMBER}."

git push --set-upstream origin "${BRANCH}"

# --- 3. Open the PR ---------------------------------------------------------
PR_BODY=$(cat <<EOF
## AMI Update — AL2023 latest

Automated update of the custom AL2023 AMI.

| Field | Value |
|-------|-------|
| New AMI | \`${AMI_ID}\` |
| Source AMI | \`${SOURCE_AMI:-unknown}\` |
| Built | ${DATE_UTC} |

:white_check_mark: Build succeeded
:white_check_mark: Validation tests passed

Closes #${ISSUE_NUMBER}
EOF
)

PR_URL=$(gh pr create \
  --repo "${GH_REPO}" \
  --base "${BASE_BRANCH}" \
  --head "${BRANCH}" \
  --title "AMI Update - AL2023 latest (${AMI_ID})" \
  --body "${PR_BODY}" \
  --label "ami-build,automation")

echo "Opened PR: ${PR_URL}"

# --- 4. Merge (or leave open for approval) ---------------------------------
if [[ "${AUTO_MERGE}" == "true" ]]; then
  echo "Auto-merging PR..."
  gh pr merge "${PR_URL}" --repo "${GH_REPO}" --squash --delete-branch \
    && gh issue comment "${ISSUE_NUMBER}" --repo "${GH_REPO}" \
         --body ":tada: PR merged and AMI \`${AMI_ID}\` is now the current AL2023 image. Closing issue."
else
  echo "AUTO_MERGE disabled — PR left open for manual approval."
  gh issue comment "${ISSUE_NUMBER}" --repo "${GH_REPO}" \
    --body ":eyes: PR opened for review: ${PR_URL}"
fi
