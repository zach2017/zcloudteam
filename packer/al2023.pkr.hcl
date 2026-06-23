packer {
  required_plugins {
    amazon = {
      version = ">= 1.3.0"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

locals {
  timestamp = formatdate("YYYYMMDD-hhmmss", timestamp())
}

# ---------------------------------------------------------------------------
# Source: AL2023 base provided at build time via -var source_ami=...
# ---------------------------------------------------------------------------
source "amazon-ebs" "al2023" {
  region        = var.region
  source_ami    = var.source_ami
  instance_type = var.instance_type
  ssh_username  = var.ssh_username

  ami_name        = "${var.ami_name_prefix}-${local.timestamp}"
  ami_description = "Custom AL2023 base, patched and hardened on ${local.timestamp}"

  # Encrypt the resulting AMI's snapshots.
  encrypt_boot = true

  tags = {
    Name        = "${var.ami_name_prefix}-${local.timestamp}"
    OS          = "al2023"
    BaseAMI     = var.source_ami
    BuiltBy     = "github-actions"
    BuildDate   = local.timestamp
    ManagedBy   = "packer"
  }

  run_tags = {
    Name = "packer-build-al2023"
  }
}

# ---------------------------------------------------------------------------
# Build: patch the OS, install baseline tooling, apply hardening, write a
# version marker the test suite checks for.
# ---------------------------------------------------------------------------
build {
  name    = "al2023-custom"
  sources = ["source.amazon-ebs.al2023"]

  provisioner "shell" {
    inline = [
      "set -euxo pipefail",
      "echo '--- Patching base OS ---'",
      "sudo dnf -y update",
      "echo '--- Installing baseline packages ---'",
      "sudo dnf -y install jq awscli amazon-ssm-agent",
      "sudo systemctl enable amazon-ssm-agent",
      "echo '--- Applying basic hardening ---'",
      "sudo dnf -y install --allowerasing aide || true",
      "echo '--- Writing custom base version marker ---'",
      "sudo mkdir -p /etc/custom-base",
      "echo \"al2023-${local.timestamp}\" | sudo tee /etc/custom-base/version",
      "echo '--- Cleaning up ---'",
      "sudo dnf clean all",
      "sudo rm -rf /tmp/* /var/tmp/*",
    ]
  }

  # Write a manifest so the workflow can extract the new AMI id.
  post-processor "manifest" {
    output     = "packer/manifest.json"
    strip_path = true
  }
}
