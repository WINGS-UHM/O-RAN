#!/usr/bin/env bash
# Run as a regular sudo-capable user on the Kubespray control-plane host.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin

group=oran-admins
base=/etc/oran-access/users
unit=/etc/systemd/system/headlamp-portforward.service
config=/etc/kubernetes/kubeadm-config.yaml

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

dry_run=0
if [[ ${1:-} == --dry-run ]]; then
  dry_run=1
  shift
fi
[[ $# == 1 ]] || fail "Usage: $0 [--dry-run] all|user1,user2"
[[ $1 != *$'\n'* ]] || fail "Expected one comma-separated list"

# Read local accounts only. UID limits and login shells exclude system users.
uid_min=$(awk '$1 == "UID_MIN" {print $2}' /etc/login.defs)
uid_max=$(awk '$1 == "UID_MAX" {print $2}' /etc/login.defs)
declare -A homes=() ids=()
eligible=()
while IFS=: read -r user _ uid _ _ home shell; do
  ((uid > 0 && uid >= ${uid_min:-1000} && uid <= ${uid_max:-60000})) || continue
  [[ $home == /* && $home != / && -d $home && -x $shell ]] || continue
  case ${shell##*/} in
    false | nologin | sync) continue ;;
  esac
  grep -Fxq -- "$shell" /etc/shells || continue
  eligible+=("$user")
  homes[$user]=$home
  ids[$user]=$uid
done </etc/passwd

if [[ $1 == all ]]; then
  users=("${eligible[@]}")
else
  [[ $1 != *, ]] || fail "Empty username"
  IFS=, read -ra requested <<<"$1"
  users=()
  for user in "${requested[@]}"; do
    user="${user#"${user%%[![:space:]]*}"}"
    user="${user%"${user##*[![:space:]]}"}"
    [[ $user =~ ^[a-zA-Z_][a-zA-Z0-9_.-]*$ ]] || fail "Invalid username: $user"
    [[ -n ${homes[$user]:-} ]] || fail "Not a local login account: $user"
    [[ " ${users[*]} " == *" $user "* ]] || users+=("$user")
  done
fi
((${#users[@]})) || fail "No local login accounts selected"

printf 'WARNING: Full Kubernetes administrator access for %s via %s\n' "${users[*]}" "$group" >&2
source_user=${ORAN_INSTALL_USER:-$(id -un)}
if [[ -z ${ORAN_INSTALL_USER:-} && -r $unit ]]; then
  source_user=$(awk -F= '$1 == "User" { print $2; exit }' "$unit")
fi
token=
if [[ -f $unit ]]; then
  [[ $source_user =~ ^[a-zA-Z_][a-zA-Z0-9_.-]*$ ]] || fail "Invalid deployment account"
  [[ -n $source_user && -n ${homes[$source_user]:-} ]] || fail "Set ORAN_INSTALL_USER to the deployment account"
  token="${OUTDIR:-${homes[$source_user]}/k8s-extra}/admin-token.txt"
  printf 'Headlamp token source: %s\n' "$token"
else
  printf 'Headlamp unit not installed. Skipping token setup.\n'
fi
if grep -Fxq 'KUBECONFIG=/root/.kube/config' /etc/environment; then
  printf 'Will back up /etc/environment and remove its root-only KUBECONFIG override.\n'
fi
if ((dry_run)); then
  printf 'Preview only. No credentials or accounts changed.\n'
  exit 0
fi

((EUID != 0)) || fail "Run as a regular user without sudo"
sudo -v
if [[ -n $token ]]; then
  sudo -H -u "$source_user" test -s "$token" ||
    fail "Missing token at $token. Check ORAN_INSTALL_USER and OUTDIR."
fi
getent group "$group" >/dev/null || sudo groupadd --system "$group"
# A root-owned path prevents members from replacing each other's files.
for dir in /etc/oran-access "$base"; do
  if sudo test -e "$dir" || sudo test -L "$dir"; then
    [[ $(sudo stat -c '%u:%G:%a' "$dir") == 0:"$group":750 ]] ||
      fail "Unsafe ownership or permissions at $dir"
  else
    sudo install -d -o root -g "$group" -m 0750 "$dir"
  fi
done

tmp=$(sudo mktemp -d "$base/.setup.XXXXXXXX")
cleanup() {
  sudo rm -f -- "$tmp/config" "$tmp/token"
  sudo rmdir -- "$tmp"
}
trap cleanup EXIT

# Run all home-directory operations as the selected account.
as_user() {
  sudo /usr/sbin/runuser -u "$user" -- "$@"
}

# Keep existing configs, including symlinks created by other tools.
managed_path() {
  if as_user test -L "$1"; then
    [[ $(as_user readlink -- "$1") == "$2" ]]
  elif as_user test -e "$1"; then
    return 1
  fi
}

publish() {
  local file=$1 target=$2 link=$3
  sudo chmod 0400 "$file"
  sudo chown "$user:$group" "$file"
  sudo mv -T -- "$file" "$target"
  as_user mkdir -p -- "${link%/*}"
  if ! as_user test -L "$link"; then
    as_user ln -sT -- "$target" "$link"
  fi
  as_user test -r "$link"
}

for user in "${users[@]}"; do
  home=${homes[$user]}
  prefix="$base/${ids[$user]}"
  kube="$home/.kube/config"
  login="$home/k8s-extra/admin-token.txt"
  printf 'Setting up %s\n' "$user"
  if managed_path "$kube" "$prefix.conf"; then
    sudo kubeadm kubeconfig user --config="$config" --client-name="$user" \
      --org=kubeadm:cluster-admins | sudo tee "$tmp/config" >/dev/null
    sudo kubectl --kubeconfig="$tmp/config" auth can-i list services --all-namespaces
  else
    printf 'Keeping existing %s\n' "$kube"
  fi
  sudo usermod -aG "$group" "$user"
  if sudo test -f "$tmp/config"; then
    publish "$tmp/config" "$prefix.conf" "$kube"
  fi
  if [[ -n $token ]]; then
    if managed_path "$login" "$prefix.token"; then
      sudo -H -u "$source_user" cat -- "$token" | sudo tee "$tmp/token" >/dev/null
      sudo test -s "$tmp/token"
      publish "$tmp/token" "$prefix.token" "$login"
    else
      printf 'Keeping existing %s\n' "$login"
    fi
  fi
done

# Some Kubespray installations force every account to read root's config.
if grep -Fxq 'KUBECONFIG=/root/.kube/config' /etc/environment; then
  sudo sed -i.oran-backup '\|^KUBECONFIG=/root/\.kube/config$|d' /etc/environment
fi
printf 'Log out and back in to refresh group membership, then run kubectl get svc -A.\n'
