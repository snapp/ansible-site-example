#!/usr/bin/env bash

set -euo pipefail

# Initialize devcontainer environment
[ -f .env ] || cp EXAMPLE.env .env; source .env
[ -f .devcontainer/.env ] || cp .devcontainer/EXAMPLE.env .devcontainer/.env
[ -f .devcontainer/bash_history ] || touch .devcontainer/bash_history

# Configure prompts for mandatory devcontainer secrets
declare -A SECRETS
SECRETS[redhat_automationhub_api_token]="Red Hat Automation Hub API Token"
SECRETS[example-ansible_ssh_key]="Example: Ansible Service Account - SSH Private Key"
SECRETS[example-ansible_become_password]="Example: Ansible Service Account - User Password"
SECRETS[example-ansible_vault_password]="Example: Ansible Service Account - Vault Password"

EXISTING_SECRETS=$(podman secret ls --format '{{.Name}}' 2>/dev/null || true)

SECRETS_MISSING=false

for key in "${!SECRETS[@]}"; do
    if ! grep -qx "${key}" <<<"${EXISTING_SECRETS}"; then
        SECRETS_MISSING=true
        break
    fi
done

# Exit cleanly if no secrets are missing
$SECRETS_MISSING || exit 0

cat <<'EOF'
Enter each secret value when prompted.
For multi-line content (PEM keys, JSON blobs), provide an absolute file path instead.

EOF

skipped=0

for key in "${!SECRETS[@]}"; do
    if grep -qx "${key}" <<<"${EXISTING_SECRETS}"; then
        echo "  [skip] ${key} already exists"
        continue
    fi

    IFS= read -r -s -p "${SECRETS[$key]}: " value </dev/tty
    echo
    value="${value//[$'\t\r\n ']}"

    if [[ -z "${value}" ]]; then
        echo "  [warn] no value provided for ${key} — devcontainer will not start" >&2
        (( skipped++ )) || true
        continue
    fi

    if [[ -r "${value}" ]]; then
        echo "  [info] File path detected; loading secret from ${value}"
        podman secret create "${key}" "${value}"
    else
        printf '%s' "${value}" | podman secret create "${key}" -
    fi
    echo "  [ok]   ${key} created"
done

if (( skipped > 0 )); then
    echo "  [error] ${skipped} required secret(s) were skipped — aborting" >&2
    exit 1
fi
