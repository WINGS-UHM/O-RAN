#!/bin/bash
################################################################################
#   Copyright (c) 2022 Nokia.                                                  #
#                                                                              #
#   Licensed under the Apache License, Version 2.0 (the "License");            #
#   you may not use this file except in compliance with the License.           #
#   You may obtain a copy of the License at                                    #
#                                                                              #
#       http://www.apache.org/licenses/LICENSE-2.0                             #
#                                                                              #
#   Unless required by applicable law or agreed to in writing, software        #
#   distributed under the License is distributed on an "AS IS" BASIS,          #
#   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.   #
#   See the License for the specific language governing permissions and        #
#   limitations under the License.                                             #
################################################################################

set -euo pipefail

echo "Installing servecm (Chart Manager) and common templates to helm3"

if ! helm plugin list | awk '{print $1}' | grep -Fx servecm >/dev/null; then
  helm plugin install https://github.com/jdolitsky/helm-servecm
fi

# Use Helm's cache for the invoking user, including any environment override.
cache_dir="$(helm env | sed -n 's/^HELM_REPOSITORY_CACHE="\(.*\)"$/\1/p')"
: "${cache_dir:?Helm did not report its repository cache directory}"
mkdir -p "$cache_dir/local/"

# The download location hardcoded in servecm no longer works.
curl -fLO https://get.helm.sh/chartmuseum-v0.15.0-linux-386.tar.gz
tar xzvf chartmuseum-v0.15.0-linux-386.tar.gz
chmod +x ./linux-386/chartmuseum
sudo cp ./linux-386/chartmuseum /usr/local/bin

repo_url="http://127.0.0.1:8879/charts"
if ! curl --silent --max-time 2 --output /dev/null "$repo_url"; then
  nohup helm servecm --port=8879 --context-path=/charts --storage local --storage-local-rootdir "$cache_dir/local/" <<EOF &
yes
EOF

  # A failed background launch must not leave the installer waiting forever.
  echo "Waiting for ChartMuseum to start"
  curl --silent --show-error --output /dev/null --max-time 3 \
    --retry 30 --retry-connrefused --retry-delay 2 --retry-max-time 60 "$repo_url"
fi

chart_dir="../ric-common/Common-Template/helm/ric-common"
chart_version="$(awk '$1 == "version:" {print $2; exit}' "$chart_dir/Chart.yaml")"
helm package -d /tmp "$chart_dir"
sudo cp "/tmp/ric-common-$chart_version.tgz" "$cache_dir/local/"
helm repo add local "$repo_url" --force-update

echo "Checking that ric-common templates were added"
helm search repo local/ric-common
