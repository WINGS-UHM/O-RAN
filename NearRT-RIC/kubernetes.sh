#!/usr/bin/env bash
# Provision a single-node Kubernetes cluster, then configure the RIC prerequisites.
set -euo pipefail

# Override these settings in the environment before running the script.
NODE_NAME="${NODE_NAME:-node1}"
METALLB_POOL="${METALLB_POOL:-192.168.50.245-192.168.50.246}"
ADD_DOCKER_GROUP="${ADD_DOCKER_GROUP:-1}"
KUBESPRAY_DIR="${KUBESPRAY_DIR:-$HOME/kubespray}"
KUBESPRAY_BRANCH="${KUBESPRAY_BRANCH:-release-2.26}"
CONTAINERMANAGER="docker"
INVDIR="${INVDIR:-$HOME/inventories/kubernetes-single}"

OUTDIR="${OUTDIR:-$HOME/k8s-extra}"
DO_LOCAL_REGISTRY="${DO_LOCAL_REGISTRY:-1}"
REGISTRY_BIND_IP="${REGISTRY_BIND_IP:-127.0.0.1}"
REGISTRY_PORT="${REGISTRY_PORT:-5000}"
DO_NFS_PROVISIONER="${DO_NFS_PROVISIONER:-1}"
NFS_EXPORT_PATH="${NFS_EXPORT_PATH:-/export/k8s}"
NFS_MOUNT_OPTIONS="${NFS_MOUNT_OPTIONS:-nfsvers=3}"
DO_HEADLAMP="${DO_HEADLAMP:-1}" # Set to 0 to skip the dashboard, token, service and login helper.

# Only our status messages get color. Keep command output and file data intact.
log() {
  local level=$1 fd=1 color='' reset=''
  shift
  case "$level" in
    ERROR)
      color=$'\033[31m'
      fd=2
      ;;
    WARN)
      color=$'\033[33m'
      fd=2
      ;;
    SUCCESS) color=$'\033[32m' ;;
  esac
  if [[ -t $fd && -z ${NO_COLOR:-} && -n $color ]]; then
    reset=$'\033[0m'
  else
    color=''
  fi
  printf '%s[%s] [%s] %s%s\n' "$color" "$(date +%H:%M:%S)" "$level" "$*" "$reset" >&"$fd"
}

fail() {
  log ERROR "$@"
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "Missing required command: $1"
}

account_home() {
  local home
  home="$(getent passwd "$1" | cut -d: -f6)" || fail "Unknown Linux account: $1"
  [[ "$home" == /* ]] || fail "No home directory configured for $1"
  printf '%s\n' "$home"
}

# Read-only discovery. A single network override selects its matching IP or device.
resolve_host_defaults() {
  local route
  INSTALL_USER="$(id -un)"
  ANSIBLE_USER="${ANSIBLE_USER:-$INSTALL_USER}"
  ANSIBLE_HOME="$(account_home "$ANSIBLE_USER")"
  DOCKER_USER="${DOCKER_USER:-$INSTALL_USER}"
  if [[ "$DO_HEADLAMP" == "1" ]]; then
    HEADLAMP_USER="${HEADLAMP_USER:-$INSTALL_USER}"
    HEADLAMP_HOME="$(account_home "$HEADLAMP_USER")"
  fi

  NODE_IP="${NODE_IP:-}"
  CALICO_IFACE="${CALICO_IFACE:-}"
  if [[ -z "$NODE_IP" && -z "$CALICO_IFACE" ]]; then
    # A kernel route lookup for a documentation address sends no packets.
    route="$(ip -4 -o route get 192.0.2.1)" || fail "No IPv4 route. Set NODE_IP or CALICO_IFACE."
    if [[ "$route" =~ [[:space:]]dev[[:space:]]+([^[:space:]]+) ]]; then
      CALICO_IFACE="${BASH_REMATCH[1]}"
    fi
    if [[ "$route" =~ [[:space:]]src[[:space:]]+([^[:space:]]+) ]]; then
      NODE_IP="${BASH_REMATCH[1]}"
    fi
  fi

  if [[ -z "$CALICO_IFACE" && -n "$NODE_IP" ]]; then
    CALICO_IFACE="$(ip -4 -o addr show to "$NODE_IP/32" | awk 'NR == 1 {split($2, dev, "@"); print dev[1]}')"
  fi
  [[ -n "$CALICO_IFACE" ]] || fail "Could not identify the network device. Set CALICO_IFACE."
  if [[ -z "$NODE_IP" ]]; then
    NODE_IP="$(ip -4 -o addr show dev "$CALICO_IFACE" scope global | awk 'NR == 1 {split($4, addr, "/"); print addr[1]}')"
  fi
  [[ -n "$NODE_IP" ]] || fail "No IPv4 address found on $CALICO_IFACE. Set NODE_IP."
  NFS_SERVER_IP="${NFS_SERVER_IP:-$NODE_IP}"
}

# Kubespray may install kubectl, so resolve the systemd executable afterwards.
resolve_kubectl_path() {
  KUBECTL_BIN="${KUBECTL_BIN:-$(type -P kubectl)}" || fail "Could not locate kubectl on PATH"
  [[ "$KUBECTL_BIN" == /* && -f "$KUBECTL_BIN" && -x "$KUBECTL_BIN" ]] ||
    fail "KUBECTL_BIN must be an absolute path to an executable file"
}

configure_ssh() {
  local SSH_KEY="$HOME/.ssh/ric-ssh" PUB_KEY_CONTENT ssh_dir="$ANSIBLE_HOME/.ssh"
  log INFO "Installing OpenSSH client/server"
  sudo apt update
  sudo apt install -y openssh-client openssh-server

  log INFO "Enabling and starting ssh service"
  sudo systemctl enable ssh
  sudo systemctl restart ssh

  log INFO "Generating internal SSH key (ric-ssh) if not present"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"

  if [ ! -f "${SSH_KEY}" ]; then
    ssh-keygen -t ed25519 -f "${SSH_KEY}" -C "ric-ansible-key" -N ""
  fi

  log INFO "Installing public key for ${ANSIBLE_USER}"
  PUB_KEY_CONTENT="$(cat "${SSH_KEY}.pub")"

  sudo -u "$ANSIBLE_USER" mkdir -p "$ssh_dir"
  sudo -u "$ANSIBLE_USER" touch "$ssh_dir/authorized_keys"

  if ! sudo grep -Fqx "$PUB_KEY_CONTENT" "$ssh_dir/authorized_keys"; then
    echo "$PUB_KEY_CONTENT" | sudo tee -a "$ssh_dir/authorized_keys" >/dev/null
  fi

  sudo chown "$ANSIBLE_USER:" "$ssh_dir" "$ssh_dir/authorized_keys"
  sudo chmod 700 "$ssh_dir"
  sudo chmod 600 "$ssh_dir/authorized_keys"

  log INFO "Testing local SSH login"
  ssh -o StrictHostKeyChecking=no -i "${SSH_KEY}" "${ANSIBLE_USER}@${NODE_IP}" "echo SSH OK"
  log SUCCESS "Local SSH login verified"
}

# The probe is advisory. Either result must let the extras phase proceed.
check_load_balancer() {
  local watch_pid ext_ip='' created_deploy=0 created_service=0

  log INFO "Creating a test LoadBalancer service"
  if kubectl create deploy echo -n default --image=hashicorp/http-echo -- /http-echo -text="ok"; then
    created_deploy=1
  else
    log WARN "Could not create the echo deployment. It may already exist."
  fi
  if kubectl expose deploy echo -n default --port 5678 --type LoadBalancer; then
    created_service=1
  else
    log WARN "Could not expose the echo service. It may already exist."
  fi

  log INFO "Waiting for EXTERNAL-IP assignment"
  kubectl get svc echo -n default -w &
  watch_pid=$!
  for _ in {1..60}; do
    ext_ip="$(kubectl get svc echo -n default -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
    [[ -n "$ext_ip" ]] && break
    sleep 1
  done
  kill "$watch_pid" 2>/dev/null || true
  wait "$watch_pid" 2>/dev/null || true

  if [[ -z "$ext_ip" ]]; then
    log WARN "No EXTERNAL-IP after 60 seconds. Use these commands to check MetalLB."
    log WARN "  kubectl describe svc echo -n default"
    log WARN "  kubectl logs -n metallb-system deploy/controller"
    log WARN "  kubectl logs -n metallb-system daemonset/speaker"
    return 0
  fi

  log SUCCESS "Assigned EXTERNAL-IP: $ext_ip"
  log INFO "Testing the LoadBalancer at http://$ext_ip:5678"
  curl -sS "http://$ext_ip:5678" || log WARN "Could not reach the echo service"

  # Leave pre-existing resources alone.
  if ((created_service)); then
    kubectl delete svc echo -n default --ignore-not-found=true || log WARN "Could not remove the echo service"
  fi
  if ((created_deploy)); then
    kubectl delete deploy echo -n default --ignore-not-found=true || log WARN "Could not remove the echo deployment"
  fi
}

# Keep the Kubespray working directory and virtual environment in this phase.
provision_cluster() (
  log INFO "Checking cluster prerequisites"
  need_cmd python3
  need_cmd git
  need_cmd sudo

  if ! ip -4 addr show | grep -F "inet ${NODE_IP}/" >/dev/null; then
    fail "NODE_IP $NODE_IP was not found on this machine. Check with 'ip -4 a'."
  fi
  if ! ip link show "$CALICO_IFACE" >/dev/null 2>&1; then
    fail "CALICO_IFACE $CALICO_IFACE does not exist. Check with 'ip link'."
  fi

  if [[ "$ADD_DOCKER_GROUP" == "1" ]]; then
    log INFO "Adding $DOCKER_USER to the docker group"
    if sudo usermod -aG docker "$DOCKER_USER"; then
      log WARN "Log in again for docker group membership to take effect"
    else
      log WARN "Could not add $DOCKER_USER to the docker group"
    fi
  fi

  configure_ssh

  log INFO "Disabling swap (runtime)"
  sudo swapoff -a || log WARN "Could not disable swap"

  if ! grep -qE "^\s*${NODE_IP}\s+${NODE_NAME}(\s|$)" /etc/hosts; then
    log INFO "Adding ${NODE_NAME} to /etc/hosts for local resolution"
    echo "${NODE_IP} ${NODE_NAME}" | sudo tee -a /etc/hosts >/dev/null
  fi

  log INFO "Setting up Python venv + Ansible dependencies"
  sudo apt update
  sudo apt install -y python3-venv python3-pip sshpass rsync jq

  python3 -m venv "$HOME/venv-kubespray"
  # shellcheck source=/dev/null
  source "$HOME/venv-kubespray/bin/activate"
  pip install -U pip
  pip install ruamel.yaml jinja2 netaddr

  if [ ! -d "$KUBESPRAY_DIR/.git" ]; then
    log INFO "Cloning Kubespray into $KUBESPRAY_DIR"
    git clone https://github.com/kubernetes-sigs/kubespray.git "$KUBESPRAY_DIR"
  fi

  log INFO "Checking out Kubespray branch ${KUBESPRAY_BRANCH}"
  cd "$KUBESPRAY_DIR"
  git fetch --all --tags
  git checkout "${KUBESPRAY_BRANCH}"

  log INFO "Installing Kubespray Python requirements"
  pip install -r requirements.txt

  log INFO "Creating inventory at $INVDIR"
  mkdir -p "$INVDIR"
  cp -a "$KUBESPRAY_DIR/inventory/sample/group_vars" "$INVDIR/"
  mkdir -p "$INVDIR/host_vars"

  INV="$INVDIR/inventory.ini"
  cat >"$INV" <<EOF
[all]
${NODE_NAME} ansible_host=${NODE_IP} ip=${NODE_IP} access_ip=${NODE_IP}

[kube_control_plane]
${NODE_NAME}

[etcd]
${NODE_NAME}

[kube_node]
${NODE_NAME}

[k8s-cluster:children]
kube_control_plane
kube_node
EOF

  touch "$INVDIR/host_vars/${NODE_NAME}.yml"

  log INFO "Writing overrides.yml"
  OVERRIDES="$INVDIR/overrides.yml"
  cat >"$OVERRIDES" <<EOF
override_system_hostname: false
docker_dns_servers_strict: false
kubectl_localhost: true
kubeconfig_localhost: true
container_manager: ${CONTAINERMANAGER}
docker_storage_options: -s overlay2
disable_swap: true
ansible_user: ${ANSIBLE_USER}
ansible_ssh_private_key_file: ~/.ssh/ric-ssh

# Single-node: allow scheduling on control plane
remove_node_taints: true

# CNI
kube_network_plugin: calico
calico_ip_auto_method: "interface=${CALICO_IFACE}"

# MetalLB layer2 requires this
kube_proxy_strict_arp: true

# Useful addons
helm_enabled: true
metrics_server_enabled: true

# MetalLB (isolated VM test: reachable mainly from inside VM)
metallb_enabled: true
metallb_protocol: layer2
metallb_config:
  address_pools:
    primary:
      ip_range:
        - "${METALLB_POOL}"
      auto_assign: true
EOF

  log INFO "Running Kubespray (this can take a while)"
  ansible-playbook -i "$INV" cluster.yml -e @"$OVERRIDES" -b -v -K
  log SUCCESS "Kubespray completed"

  log INFO "Configuring kubectl for current user"
  mkdir -p "$HOME/.kube"
  if [ -f "$INVDIR/artifacts/admin.conf" ]; then
    sudo cp -f "/etc/kubernetes/admin.conf" "$HOME/.kube/config"
    sudo chmod 600 "$HOME/.kube/config"
    sudo chown "$INSTALL_USER" "$HOME/.kube/config"
  else
    log WARN "admin.conf not found at $INVDIR/artifacts/admin.conf"
  fi

  log INFO "Checking Kubernetes nodes and pods"
  sudo chown "root:$INSTALL_USER" /etc/kubernetes/admin.conf
  sudo chmod 640 /etc/kubernetes/admin.conf
  need_cmd kubectl

  kubectl get nodes -o wide
  kubectl get pods -A | sed -n '1,80p'

  log INFO "MetalLB status"
  kubectl get pods -n metallb-system || log WARN "Could not list MetalLB pods"

  log INFO "Creating MetalLB L2Advertisement"
  cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: primary
  namespace: metallb-system
spec:
  ipAddressPools:
    - primary
  interfaces:
    - "${CALICO_IFACE}"
EOF

  kubectl get ipaddresspool -A
  kubectl get l2advertisement -A

  check_load_balancer
)

configure_proxy() {
  log INFO "Installing systemd service for kubectl proxy (localhost:8888)"

  sudo tee /etc/systemd/system/kube-local-proxy.service >/dev/null <<EOF
[Unit]
Description=Kubernetes Local Proxy Service (kubectl proxy)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
Restart=always
User=root
Environment=KUBECONFIG=/root/.kube/config
ExecStart="$KUBECTL_BIN" proxy \
  --accept-hosts='.*' \
  --accept-paths='^/api/v1/namespaces/kube-system/services/https:kubernetes-dashboard:/proxy/.*' \
  --address=127.0.0.1 \
  --port=8888
StandardOutput=journal+console
StandardError=journal+console

[Install]
WantedBy=multi-user.target
EOF

  # Ensure root has kubeconfig too (so systemd service can read it)
  sudo mkdir -p /root/.kube
  sudo cp -f "$HOME/.kube/config" /root/.kube/config
  sudo chmod 600 /root/.kube/config
  sudo chown root -R /root/.kube/config

  sudo systemctl daemon-reload
  sudo systemctl enable --now kube-local-proxy.service
  log SUCCESS "Kubernetes proxy service enabled"
}

export_headlamp_token() {
  local hassecret secretid token
  log INFO "Creating the Headlamp admin account and exporting its login token"

  kubectl create serviceaccount admin -n default >/dev/null 2>&1 || true
  kubectl create clusterrolebinding cluster-default-admin \
    --clusterrole=cluster-admin \
    --serviceaccount=default:admin >/dev/null 2>&1 || true

  # Handle newer k8s where secrets are not auto-created
  hassecret="$(kubectl get serviceaccount admin -n default -o 'jsonpath={.secrets}' 2>/dev/null || true)"

  secretid=""
  if [[ -n "$hassecret" ]]; then
    secretid="$(kubectl get serviceaccount admin -n default -o 'go-template={{(index .secrets 0).name}}')"
  else
    kubectl -n default apply -f - >/dev/null <<'EOF'
apiVersion: v1
kind: Secret
metadata:
  name: admin-secret
  annotations:
    kubernetes.io/service-account.name: admin
type: kubernetes.io/service-account-token
EOF
    secretid="admin-secret"
  fi

  token=""
  for _ in {1..10}; do
    token="$(kubectl get secrets "$secretid" -n default -o 'go-template={{.data.token}}' 2>/dev/null | base64 -d || true)"
    [[ -n "$token" ]] && break
    sleep 3
  done

  if [[ -z "$token" ]]; then
    fail "Failed to get the admin token from secret $secretid"
  fi

  printf "%s" "$token" >"$OUTDIR/admin-token.txt"
  chmod 644 "$OUTDIR/admin-token.txt"
  log SUCCESS "Exported the Headlamp login token to $OUTDIR/admin-token.txt"
}

export_kubeconfig() {
  log INFO "Exporting kubeconfig to $OUTDIR/kubeconfig"
  cp -f "$HOME/.kube/config" "$OUTDIR/kubeconfig"
  chmod 644 "$OUTDIR/kubeconfig"
}

configure_registry() {
  if [[ "$DO_LOCAL_REGISTRY" == "1" ]]; then
    need_cmd docker
    log INFO "Starting local docker registry on ${REGISTRY_BIND_IP}:${REGISTRY_PORT}"
    if ! sudo docker ps -a --format '{{.Names}}' | grep -Fx 'local-registry' >/dev/null; then
      sudo docker create --restart=always \
        -p "${REGISTRY_BIND_IP}:${REGISTRY_PORT}:5000" \
        --name local-registry registry:2
    fi
    sudo docker start local-registry
    log SUCCESS "Local Docker registry started"
  fi
}

configure_storage() {
  if [[ "$DO_NFS_PROVISIONER" == "1" ]]; then
    need_cmd helm
    if helm -n default status nfs-subdir-external-provisioner 2>/dev/null | grep -F "STATUS: failed" >/dev/null; then
      log WARN "Removing the failed NFS provisioner release before retrying"
      helm -n default uninstall nfs-subdir-external-provisioner || true
    fi
    log INFO "Ensuring NFS client tools are installed (nfs-common)"
    sudo apt-get update -y
    sudo apt-get install -y nfs-kernel-server nfs-common
    # Create export directory
    sudo mkdir -p "$NFS_EXPORT_PATH"
    sudo chown nobody:nogroup "$NFS_EXPORT_PATH"
    sudo chmod 777 "$NFS_EXPORT_PATH"

    # Add export rule if not already present
    if ! grep -q "$NFS_EXPORT_PATH" /etc/exports; then
      echo "$NFS_EXPORT_PATH *(rw,sync,no_subtree_check,no_root_squash)" | sudo tee -a /etc/exports
    fi

    sudo exportfs -ra
    sudo systemctl enable --now nfs-kernel-server
    if [[ -z "$NFS_SERVER_IP" ]]; then
      fail "DO_NFS_PROVISIONER is enabled but NFS_SERVER_IP is empty"
    fi

    log INFO "Installing nfs-subdir-external-provisioner (default StorageClass)"
    helm repo add nfs-subdir-external-provisioner \
      https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner/ >/dev/null 2>&1 || true
    helm repo update >/dev/null

    cat >"$OUTDIR/nfs-provisioner-values.yaml" <<EOF
nfs:
  server: "$NFS_SERVER_IP"
  path: "$NFS_EXPORT_PATH"
  mountOptions:
    - "$NFS_MOUNT_OPTIONS"
storageClass:
  defaultClass: true
EOF

    helm upgrade --install nfs-subdir-external-provisioner \
      nfs-subdir-external-provisioner/nfs-subdir-external-provisioner \
      -f "$OUTDIR/nfs-provisioner-values.yaml" --wait --timeout 5m
  fi

  # The RIC installer checks for this class even with an existing provisioner.
  cat <<'EOF' | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs
provisioner: cluster.local/nfs-subdir-external-provisioner
parameters:
  archiveOnDelete: "false"
reclaimPolicy: Delete
volumeBindingMode: Immediate
allowVolumeExpansion: true
EOF
  log SUCCESS "Applied the nfs storage class"
}

install_headlamp() {
  need_cmd helm
  log INFO "Installing Headlamp"
  if ! helm repo list | awk '{print $1}' | grep -Fx headlamp >/dev/null; then
    helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
  fi
  helm repo update

  kubectl get ns headlamp >/dev/null 2>&1 || kubectl create ns headlamp

  helm upgrade --install headlamp headlamp/headlamp \
    --namespace headlamp

  if kubectl rollout status deploy/headlamp -n headlamp --timeout=180s; then
    log SUCCESS "Headlamp is ready"
  else
    log WARN "Headlamp rollout did not report ready within 180 seconds"
  fi
}

configure_headlamp() {
  # A previous run may have completed the shared extras with Headlamp disabled.
  local deployment
  need_cmd kubectl
  deployment="$(kubectl -n headlamp get deployment headlamp --ignore-not-found -o name)"
  if [[ -z "$deployment" ]]; then
    install_headlamp
  else
    log INFO "Headlamp is already installed"
  fi

  log INFO "Installing the Headlamp port-forward service"
  sudo -u "$HEADLAMP_USER" test -x "$KUBECTL_BIN" || fail "$HEADLAMP_USER needs to run $KUBECTL_BIN"
  sudo -u "$HEADLAMP_USER" test -r "$HEADLAMP_HOME/.kube/config" || fail "$HEADLAMP_USER needs to read $HEADLAMP_HOME/.kube/config"

  sudo tee /etc/systemd/system/headlamp-portforward.service >/dev/null <<EOF
[Unit]
Description=Start Headlamp Dashboard on reboots
After=network-online.target kubelet.service
Wants=network-online.target kubelet.service

[Service]
Type=simple
User=$HEADLAMP_USER
Environment="HOME=$HEADLAMP_HOME"
Environment="KUBECONFIG=$HEADLAMP_HOME/.kube/config"
Environment=PATH=/snap/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ExecStart="$KUBECTL_BIN" -n headlamp port-forward svc/headlamp 8080:80
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

  sudo systemctl daemon-reload
  sudo systemctl enable headlamp-portforward.service
  sudo systemctl start headlamp-portforward.service
  log SUCCESS "Headlamp port forwarding enabled at boot. Dashboard URL is http://127.0.0.1:8080"

  # Resolve HOME and read the token when the caller runs get-headlamp.
  sudo tee /usr/local/bin/get-headlamp >/dev/null <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

TOKEN_FILE="${OUTDIR:-$HOME/k8s-extra}/admin-token.txt"

if ! systemctl is-active --quiet headlamp-portforward; then
  echo "Headlamp service is not running." >&2
  exit 1
fi

if [[ ! -f "$TOKEN_FILE" ]]; then
  echo "Token file not found at $TOKEN_FILE" >&2
  exit 1
fi

if ! TOKEN=$(cat -- "$TOKEN_FILE") || [[ -z "$TOKEN" ]]; then
  echo "Token file is unreadable or empty at $TOKEN_FILE" >&2
  exit 1
fi

echo "Dashboard running at http://localhost:8080"
echo "Login token = $TOKEN"
EOF
  sudo chmod +x /usr/local/bin/get-headlamp

  if [[ -z "$deployment" || ! -s "$OUTDIR/admin-token.txt" ]]; then
    export_headlamp_token
  fi
  log SUCCESS "Installed get-headlamp. Run it to display the dashboard URL and login token."
}

configure_extras() {
  local done_marker="$OUTDIR/kubernetes-extra-done"
  need_cmd sudo
  need_cmd systemctl
  mkdir -p "$OUTDIR"
  if [[ -f "$done_marker" ]]; then
    log SUCCESS "Cluster extras already configured ($done_marker exists)"
    return 0
  fi

  log INFO "Checking prerequisites for cluster extras"
  need_cmd kubectl
  if [[ ! -f "$HOME/.kube/config" ]]; then
    fail "$HOME/.kube/config not found. Check the Kubespray configuration."
  fi

  configure_proxy
  export_kubeconfig
  configure_registry
  configure_storage

  log INFO "Applying inotify sysctl tuning"
  sudo tee /etc/sysctl.d/99-kube.conf >/dev/null <<'EOF'
fs.inotify.max_user_instances=1024
fs.inotify.max_user_watches=1000448
EOF
  sudo sysctl -p /etc/sysctl.d/99-kube.conf >/dev/null

  touch "$done_marker"
  log SUCCESS "Cluster extras configured"
  log SUCCESS "  Kubeconfig: $OUTDIR/kubeconfig"
}

resolve_host_defaults
log INFO "Using $NODE_IP on $CALICO_IFACE, Ansible user $ANSIBLE_USER, NFS server $NFS_SERVER_IP"
provision_cluster
resolve_kubectl_path
configure_extras
if [[ "$DO_HEADLAMP" == "1" ]]; then
  configure_headlamp
else
  log INFO "Skipping Headlamp, its login token, port-forward service and get-headlamp"
fi
