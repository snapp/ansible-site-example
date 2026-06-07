#!/usr/bin/env bash

set -euo pipefail

echo Restrict podman secret file permissions
for f in $(find /run/secrets -maxdepth 1 -type f); do
  sudo chown ansible "${f}"
  chmod 0600 "${f}"
done

echo Set Mise tool configuration globally
mkdir -p "${HOME}/.config/mise"
[[ -r "${HOME}/.config/mise/config.toml" ]] || ln -s "$(pwd)/.devcontainer/mise.toml" "${HOME}/.config/mise/config.toml"

echo Install Mise tool dependencies
mise install

echo Activate mise
eval "$(mise activate bash)"

echo Enable mise completions
mkdir -p "${HOME}/.local/share/bash-completion/completions/"
mise completion bash --include-bash-completion-lib > "${HOME}/.local/share/bash-completion/completions/mise"

echo Enable Pre-Commit Linters
for workspace in $(find /workspaces/ansible-* -maxdepth 1 -iname .pre-commit-config.yaml); do
cd "${workspace%%/.*}"
pre-commit install
done

echo Generate Ansible configuration including Red Hat Ansible Automation Hub
cat > "${HOME}/.ansible.cfg" <<EOF
[defaults]
collections_path = ${HOME}/.ansible/collections:/workspaces/collections:/usr/share/ansible/collections
inventory = /workspaces/ansible-site-example/inventory/
vault_password_file = /run/secrets/example-ansible_vault_password
deprecation_warnings=false
python_warnings=ignore

[inventory]
enable_plugins = yaml, script, cloud.terraform.terraform_provider, redhat.satellite.foreman, ansible.builtin.constructed
cache = true
cache_plugin = jsonfile
cache_connection = ${HOME}/.ansible/inventory_cache
cache_prefix = ansible_site_example_
cache_timeout = 3600
[galaxy]
server_list = redhat_automation_hub_certified, redhat_automation_hub_validated, community
#server_list = private_automation_hub.rh-certified, private_automation_hub.community, redhat_automation_hub

[galaxy_server.community]
url=https://galaxy.ansible.com/

[galaxy_server.private_automation_hub.rh-certified]
url=https://aap.lab.example.org/api/galaxy/content/rh-certified/
# ignore-certs=true

[galaxy_server.private_automation_hub.community]
url=https://aap.lab.example.org/api/galaxy/content/community
# ignore-certs=true

[galaxy_server.redhat_automation_hub_certified]
url=https://console.redhat.com/api/automation-hub/content/published/
auth_url=https://sso.redhat.com/auth/realms/redhat-external/protocol/openid-connect/token
token=${REDHAT_AUTOMATION_HUB_API_TOKEN}

[galaxy_server.redhat_automation_hub_validated]
url=https://console.redhat.com/api/automation-hub/content/validated/
auth_url=https://sso.redhat.com/auth/realms/redhat-external/protocol/openid-connect/token
token=${REDHAT_AUTOMATION_HUB_API_TOKEN}
EOF

echo Update Ansible Dependencies
ansible-galaxy collection install -r /workspaces/ansible-site-example/collections/requirements.yml
ansible-galaxy role install -r /workspaces/ansible-site-example/collections/requirements.yml

echo Clone Dependencies to Workspace
[[ -d /workspaces/ansible-collection-apps ]] || git clone https://github.com/snapp/ansible-collection-apps.git /workspaces/ansible-collection-apps
[[ -d /workspaces/ansible-collection-soe ]] || git clone https://github.com/snapp/ansible-collection-soe.git /workspaces/ansible-collection-soe
[[ -d /workspaces/terraform-modules-libvirt ]] || git clone https://github.com/snapp/terraform-modules-libvirt.git /workspaces/terraform-modules-libvirt
[[ -d /workspaces/terraform-modules-openstack ]] || git clone https://github.com/snapp/terraform-modules-openstack.git /workspaces/terraform-modules-openstack
[[ -d /workspaces/terraform-modules-vsphere ]] || git clone https://github.com/snapp/terraform-modules-vsphere.git /workspaces/terraform-modules-vsphere
[[ -d /workspaces/image_builder ]] || git clone https://github.com/snapp/image_builder.git /workspaces/image_builder

echo Configure Openstack CLI
mkdir -p "${HOME}/.config/openstack/"
cat > "${HOME}/.config/openstack/config.yaml" <<'EOF'
---

clouds:
  lab:
    identity_api_version: 3
    region_name: regionOne
    interface: public
    auth_type: v3applicationcredential  # password
    auth:
      auth_url: https://overcloud.tamlab.brq2.redhat.com:13000
      user_domain_name: Default
      project_domain_name: Default
      project_name: snapp
      project_id: af1366ed55b040b4bd2e93b5d000bae5
EOF
cat > "${HOME}/.config/openstack/secure.yaml" <<'EOF'
---

clouds:
  lab:
    auth_type: v3applicationcredential
    auth:
      application_credential_id: c5d8ac9f963b46d2901231ae44e933ff
      application_credential_secret: xIr3jO79Tu02c7Di0MsPK_iUf44iqnykyVPwsArHo_ok5JQXyGy3dDo9FN5JnTd33uYpuWDmSgPZ6gtTO57uOQ
EOF

echo Configure browser access via code-server
mkdir -p "${HOME}/.config/code-server/"
cat > "${HOME}/.config/code-server/config.yaml" <<'EOF'
bind-addr: 0.0.0.0:8080
auth: password
password: example.org
cert: false
EOF
echo Start code-server
mise run code-server-start
