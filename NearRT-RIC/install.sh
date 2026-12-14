#!/usr/bin/env bash
# Run as a regular user. The individual setup scripts call sudo where needed.
set -euo pipefail

red='' green='' reset=''
if [[ -t 2 && -z ${NO_COLOR:-} ]]; then
  red=$'\033[31m'
  green=$'\033[32m'
  reset=$'\033[0m'
fi

fail() {
  printf '%s[ERROR] %s%s\n' "$red" "$1" "$reset" >&2
  exit "${2:-1}"
}

# Require an explicit LAN allocation before even initializing the submodule.
if [[ ! ${METALLB_POOL:-} =~ [^[:space:]] ]]; then
  fail 'METALLB_POOL is required. Run METALLB_POOL="<start-ip>-<end-ip>" RIC_VERSION=j ./install.sh'
fi
export METALLB_POOL

version="${RIC_VERSION:-j}"
version="${version,,}"
printf '[INFO] Near-RT RIC %s-release selected. Installation starts in 2 seconds.\n' "${version^}" >&2
sleep 2

step() {
  stage="[$1/7] $2"
  printf '\n%s\n' "$stage" >&2
}

step 1 "Initialize the pinned ric-dep submodule"
trap 'fail "$stage failed (exit $?)" "$?"' ERR
script_path="$(realpath -- "${BASH_SOURCE[0]}")"
cd -- "${script_path%/*}"
git submodule update --init --recursive -- ric-dep

step 2 "Configure NGINX"
./nginx.sh

step 3 "Provision Kubernetes and its add-ons"
./kubernetes.sh

step 4 "Copy the Helm helper into ric-dep"
cp ./install_common_templates_to_helm.sh ./ric-dep/bin/

step 5 "Install the RIC common Helm templates"
cd ./ric-dep/bin
./install_common_templates_to_helm.sh

step 6 "Deploy the Near-RT RIC ${version^}-release"
recipe="../RECIPE_EXAMPLE/example_recipe_oran_${version}_release.yaml"
[[ -f "$recipe" ]] || fail "RIC recipe not found at $recipe"

# The pinned installer only supports these extra components from H onward.
extras=()
args=(-f "$recipe")
if [[ "$version" == [h-z] ]]; then
  extras=(influxdb jaegeradapter)
  args+=(-c "${extras[*]}")
fi
./install "${args[@]}"

# Upstream ends its component loop with sleep, which can hide Helm failures.
prefix="$(awk '$1 == "releasePrefix:" {print $2; exit}' "$recipe")"
deployed="$(helm list --namespace ricplt --deployed --short)"
for component in infrastructure dbaas appmgr rtmgr e2mgr e2term a1mediator \
  submgr vespamgr o1mediator alarmmanager "${extras[@]}"; do
  grep -Fxq -- "$prefix-$component" <<<"$deployed" ||
    fail "Helm release $prefix-$component was not deployed in ricplt"
done

step 7 "Read the RIC service endpoints"
cd ../..
source ./get-env.sh

printf '%s[SUCCESS] Near-RT RIC installation complete.%s\n' "$green" "$reset" >&2
printf 'To export the endpoints in your shell, run source %q\n' "$PWD/get-env.sh"
