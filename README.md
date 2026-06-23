# Automated AL2023 AMI Pipeline

GitHub Actions pipeline that rebuilds a custom Amazon Linux 2023 AMI on a
schedule (or on demand), tracks progress in a GitHub Issue, validates the
image on a live EC2 instance, and opens a PR with the updated AMI id.

## Current AMIs

| OS     | AMI ID            |
|--------|-------------------|
| AL2023 | `ami-PLACEHOLDER` |

## How it works

1. **Issue creation** — opens an issue titled `AMI Update - AL2023 latest`.
2. **Build & test** — resolves the latest AL2023 base from SSM, runs Packer to
   patch/harden it, then launches a throwaway instance and validates it via SSM.
3. **Track** — each phase posts a status comment (build status, AMI id, results).
4. **PR** — opens a PR updating `ami-config/ami.json` + this README, links the
   issue, and squash-merges on success (set `AUTO_MERGE=false` to require approval).

## Required configuration

| Secret               | Purpose                                      |
|----------------------|----------------------------------------------|
| `AWS_OIDC_ROLE_ARN`  | IAM role assumed via OIDC (EC2 + SSM + AMI perms) |
| `GITHUB_TOKEN`       | provided automatically by Actions            |

### IAM role notes
The OIDC role needs permissions for: `ec2:RunInstances`, `ec2:TerminateInstances`,
`ec2:Describe*`, `ec2:CreateImage`/`RegisterImage`, snapshot + tag actions,
`ssm:SendCommand`, `ssm:GetCommandInvocation`, and `ssm:GetParameters`.
Test instances must use an instance profile (`ec2-ssm-test-profile`) with the
`AmazonSSMManagedInstanceCore` policy attached.

## Manual run
Actions tab → **AMI Build - AL2023** → *Run workflow*.
