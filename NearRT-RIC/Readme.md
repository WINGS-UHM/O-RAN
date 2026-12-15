# Near-RT RIC Deployment

Deploy the **O-RAN SC Near-RT RIC** on a single-node Kubernetes cluster.

**Quick links**

- [Install](#install-the-near-rt-ric) · [Verify](#verify-the-deployment) · [Grant local user access](#grant-local-user-access) · [Headlamp](#optional-headlamp-dashboard)
- [Initialize ric-dep](#initialize-the-ric-dep-submodule-manually) · [Kubernetes configuration](#kubernetes-configuration) · [Manual deployment](#manual-near-rt-ric-deployment)
- [Helper scripts](#helper-scripts) · [Repository structure](#repository-structure) · [Deployment output](#deployment-output)

## Install the Near-RT RIC

> [!WARNING]
> **Do not run the installer or individual deployment scripts with `sudo` or from a root shell.**
> The scripts use the current Linux account to configure SSH, Kubernetes,
> Helm and Headlamp. Running as root can put configuration in `/root` or leave
> files owned by root, causing permission errors for your regular account.
> Run the commands as a regular user with `sudo` privileges. The scripts call
> `sudo` when needed. Enter your password when prompted.

[Clone the repository](../README.md#get-started), then run `./install.sh` from
`O-RAN/` or `O-RAN/NearRT-RIC/`. The root entry is a symbolic link to
[`NearRT-RIC/install.sh`](install.sh). Both paths run the same installer.
A normal Git clone on Linux preserves the scripts' executable permissions,
so no `chmod +x` step is needed.

Replace `METALLB_POOL` with [unused addresses reserved on your LAN](#user-required).
This is the only required setting. The installer detects the Linux account,
node IP and network interface. Review the [optional overrides](#optional)
if your host has multiple interfaces.

Choose **one** of the following commands. The first shows the default
**J-release** with Headlamp enabled. You can omit `RIC_VERSION=j`.

```bash
METALLB_POOL="192.168.50.245-192.168.50.246" RIC_VERSION=j ./install.sh
```

To deploy **M-release** and skip Headlamp, set `RIC_VERSION=m` and
`DO_HEADLAMP=0`. You can use either override independently.

```bash
METALLB_POOL="192.168.50.245-192.168.50.246" RIC_VERSION=m DO_HEADLAMP=0 ./install.sh
```

An unset, empty or whitespace-only `METALLB_POOL` stops the installer before
it touches Git or NGINX. Otherwise, the installer displays the selected RIC
release and pauses for two seconds before step 1. It stops if a step fails.

### What the installer does

1. Initialize `ric-dep` at the commit pinned by this repository.
2. Configure NGINX and authentication with `nginx.sh`.
3. Run `kubernetes.sh` to provision Kubernetes and its enabled add-ons.
4. Copy the modified Helm helper into `ric-dep/bin/`. This changes the submodule working tree.
5. Run the helper to install the common Helm templates.
6. Deploy the selected RIC recipe and check its Helm releases. H-release and later include InfluxDB and Jaeger Adapter.
7. Source `get-env.sh` to display the service endpoints.

## Verify the deployment

Run these checks as the same user who started the installer.

```bash
helm list -n ricplt
kubectl get pods -n ricplt
kubectl get services -n ricplt
```

Check that the RIC releases show `deployed` and the platform pods become
ready. The Kong proxy service (`r4-infrastructure-kong-proxy` in the default
recipe) should have an `EXTERNAL-IP` from your MetalLB pool.

The installer prints endpoints in its own shell. To export them in your
current shell, run the following from `O-RAN/`.

```bash
source ./NearRT-RIC/get-env.sh
```

`KONG_PROXY` contains the service's internal cluster IP. Use the
`EXTERNAL-IP` shown by `kubectl` for access from the LAN. If you enabled
Headlamp, run `get-headlamp` to display the [dashboard](#optional-headlamp-dashboard)
URL and login token.

## Grant local user access

Run [`setup-oran-access.sh`](setup-oran-access.sh) separately after deployment
on the control-plane host. Start from `O-RAN/` as a regular user with sudo
privileges. Preview the account list first, then run the same command without
`--dry-run` to enroll those users.

```bash
./NearRT-RIC/setup-oran-access.sh --dry-run admin,nexus
./NearRT-RIC/setup-oran-access.sh admin,nexus
```

> [!WARNING]
> This grants **cluster administrator** access. Use `all` only if you trust
> every eligible local user to administer the cluster and read its secrets.
> The Headlamp token also grants administrator access.

To enroll every eligible local account instead, use

```bash
./NearRT-RIC/setup-oran-access.sh --dry-run all
./NearRT-RIC/setup-oran-access.sh all
```

Both forms select local accounts with a regular UID, an existing home directory
and an interactive shell listed in `/etc/shells`. The helper excludes root.
Enrollment adds members to `oran-admins`. It preserves existing personal files
and does not remove previous members. Run it again to enroll new users.

The helper generates a separate [kubeadm credential](https://kubernetes.io/docs/tasks/administer-cluster/kubeadm/kubeadm-certs/#generating-kubeconfig-files-for-additional-users)
for each managed account. It links `~/.kube/config` and, when Headlamp is
installed, `~/k8s-extra/admin-token.txt` to private files under
`/etc/oran-access/users/`. It uses the Headlamp service user to find the
original token. Set `ORAN_INSTALL_USER` or `OUTDIR` if the installer used a
different account or output directory. Rerun after token rotation to refresh
managed copies and reissue managed certificates.

If `/etc/environment` contains `KUBECONFIG=/root/.kube/config`, the helper
backs it up to `/etc/environment.oran-backup` and removes those exact lines
system-wide. Other explicit kubeconfig selections stay in place.

Log out and back in, then run `id -nG` and `kubectl get svc -A`. If Headlamp
is enabled, run `get-headlamp`. Removing a Linux group membership alone cannot
invalidate credentials that a user has already copied.

## Initialize the ric-dep submodule manually

The [repository clone command](../README.md#get-started) initializes `ric-dep`
automatically. The installer also handles this step. For a manual installation
after cloning without `--recurse-submodules`, run this from the `O-RAN` repository root.

```bash
git submodule update --init --recursive
```

Git fetches `NearRT-RIC/ric-dep` from O-RAN SC Gerrit at the commit
recorded by `O-RAN`. Use `--remote` with `git submodule update` only when
you intend to follow upstream `master` beyond that pinned revision.

## Kubernetes configuration

Pass settings as environment variables before `./install.sh`. The installer
forwards Kubernetes settings to [`kubernetes.sh`](kubernetes.sh).

### USER REQUIRED

- `METALLB_POOL: <start-ip>-<end-ip>` - Reserve LAN addresses for Kubernetes `LoadBalancer` services. Keep the range outside DHCP allocation and exclude addresses already in use.

One address covers the RIC Kong proxy. Reserve a second if an xApp or
another service will need its own address. MetalLB advertises assigned
addresses on the LAN through `CALICO_IFACE`.

Only a direct invocation of `kubernetes.sh` falls back to
`192.168.50.245-192.168.50.246`. The master installer requires an explicit range.

### OPTIONAL

The script uses the current Linux account and asks the kernel which IPv4
address and interface it would use to reach an external network. The lookup
sends no packets. Override the settings below as needed.

On a host with multiple interfaces, set `CALICO_IFACE` to select the LAN
for MetalLB. The script picks the first global IPv4 address on that interface.
If you set only `NODE_IP`, it finds the interface that owns the address.
Setting both preserves both values.

#### RIC release

- `RIC_VERSION: j` - Select the release recipe for `install.sh`, for example `m`.

#### Node and network

- `NODE_NAME: node1` - Identifies the node in the Ansible inventory and `/etc/hosts`.
- `NODE_IP: auto` - Local IPv4 address used for SSH and Kubernetes node traffic.
- `ANSIBLE_USER: $(id -un)` - Existing Linux account with SSH access and `sudo` privileges for Kubespray.
- `CALICO_IFACE: auto` - Network interface used by Calico and MetalLB to reach the LAN.
- `DOCKER_USER: $(id -un)` - Account added to the Docker group when `ADD_DOCKER_GROUP=1`.
- `HEADLAMP_USER: $(id -un)` - Linux account for the Headlamp port forward. An override must have a readable `.kube/config` in its home directory.
- `KUBECTL_BIN: $(type -P kubectl)` - Absolute path to the executable for both systemd services. The script resolves it after Kubespray finishes.

#### Kubespray and output paths

- `KUBESPRAY_DIR: $HOME/kubespray` - Directory for the Kubespray checkout.
- `KUBESPRAY_BRANCH: release-2.26` - Kubespray branch used to provision the cluster.
- `INVDIR: $HOME/inventories/kubernetes-single` - Directory for the generated Ansible inventory and overrides.
- `OUTDIR: $HOME/k8s-extra` - Directory for the exported kubeconfig, Headlamp token and setup marker.

#### Registry and storage

- `REGISTRY_BIND_IP: 127.0.0.1` - Host address for the local Docker registry. The default limits access to this host.
- `REGISTRY_PORT: 5000` - Available host port for the registry.
- `NFS_SERVER_IP: $NODE_IP` - Address the NFS provisioner uses to reach the server. Override it if the server uses a different address.
- `NFS_EXPORT_PATH: /export/k8s` - Directory exported for persistent storage.
- `NFS_MOUNT_OPTIONS: nfsvers=3` - Mount option passed to the NFS provisioner.

#### Feature flags

Set a feature flag to `0` to skip that step or `1` to enable it.

- `ADD_DOCKER_GROUP: 1` - Add `DOCKER_USER` to the Docker group.
- `DO_LOCAL_REGISTRY: 1` - Create and start the local Docker registry.
- `DO_NFS_PROVISIONER: 1` - Configure the NFS server and install the provisioner.
- `DO_HEADLAMP: 1` - Install the [Headlamp dashboard](#optional-headlamp-dashboard), login token, port-forward service and `get-headlamp`.

#### Terminal output

- `NO_COLOR: unset` - Set to `1` to disable colors in the script's terminal messages.

## Manual Near-RT RIC deployment

Use this sequence only if you want to run the steps individually. Start from
`O-RAN/` as your regular user, ensure [`ric-dep` is initialized](#initialize-the-ric-dep-submodule-manually)
and run the scripts **without `sudo`**. Set `version` to the lowercase release
letter to select the YAML recipe. The example defaults to J-release.

Substitute your [reserved MetalLB range](#user-required) in the example below.
Add any [Kubernetes overrides](#optional) before `./kubernetes.sh` on the same line.

The `cp` step replaces the upstream Helm helper with the version in `NearRT-RIC/`.
Git will show local changes in the `ric-dep` submodule after this step.

> [!WARNING]
> Use `-c "influxdb jaegeradapter"` only with **H-release or later**.
> For older releases, omit `-c` and its quoted component list from the `./install` command.

```bash
cd NearRT-RIC
./nginx.sh
METALLB_POOL="192.168.50.245-192.168.50.246" ./kubernetes.sh
cp ./install_common_templates_to_helm.sh ./ric-dep/bin
cd ric-dep/bin
./install_common_templates_to_helm.sh
version=j   # change variable according to release preference. Latest version `m`
./install -f ../RECIPE_EXAMPLE/example_recipe_oran_${version}_release.yaml -c "influxdb jaegeradapter"
cd ../..
source ./get-env.sh
```

## Optional Headlamp dashboard

Headlamp is enabled by default (`DO_HEADLAMP=1`). Set `DO_HEADLAMP=0` on
`./install.sh` to skip the dashboard, login token, `headlamp-portforward.service`
and `get-headlamp`. For a manual deployment, use this command for the Kubernetes step.

```bash
METALLB_POOL="192.168.50.245-192.168.50.246" DO_HEADLAMP=0 ./kubernetes.sh
```

This leaves any existing Headlamp installation untouched. To add Headlamp
later, keep your pool setting and omit `DO_HEADLAMP=0` on the next run.

Immediately after the Headlamp rollout check, `kubernetes.sh` creates,
enables and starts `headlamp-portforward.service`, then installs
`/usr/local/bin/get-headlamp`. The service runs as `HEADLAMP_USER`, reads
that account's `~/.kube/config` and forwards local port 8080 to port 80
on `svc/headlamp`. The Kubernetes service account for the login token remains
`admin`. Open [Headlamp](http://127.0.0.1:8080) on the cluster host.
Systemd starts the forward at boot and restarts it after five seconds if it exits.

Run `get-headlamp` as the user who ran setup to display the dashboard URL
and login token. The helper checks that the service is active and reads
`~/k8s-extra/admin-token.txt` on each invocation. If you set a custom
`OUTDIR` during setup, use the same setting when running the helper.

The `kubernetes-extra-done` marker in `$OUTDIR` (default `~/k8s-extra`)
covers the shared cluster extras. With Headlamp enabled, the script checks
for the dashboard separately and refreshes the service and login helper.
If an older manual port forward occupies port 8080, stop that forward before
switching to the service.

Use these commands to check the service and recent logs. Your account needs
access to the system journal to view the logs.

```bash
systemctl status headlamp-portforward.service
journalctl -u headlamp-portforward.service -n 30 --no-pager
```

## Helper scripts

Run these commands from `NearRT-RIC/` as your regular user. The installer
uses [`get-env.sh`](get-env.sh) to display endpoints. The other helpers run
only when you invoke them separately.

| Task | Command | When to use it |
| --- | --- | --- |
| [Export endpoints](#verify-the-deployment) | `source ./get-env.sh` | Load the current RIC service addresses into your shell. |
| [Grant local access](#grant-local-user-access) | `./setup-oran-access.sh --dry-run admin,nexus` | Preview the users who would receive cluster administrator access. |
| [Restore DNS](#restore-dns) | `./fix-dns.sh eno1 8.8.8.8 8.8.4.4` | Repair host name resolution after a network change. |
| [Enable real-time scheduling](#enable-real-time-scheduling) | `./real_time_grp.sh` | Allow the current user to request real-time priority and lock memory. |
| [Tune the Ethernet adapter](#tune-the-ethernet-adapter) | `./transport_scoket_tune.sh` | Adjust an Intel X710 10 GbE adapter after checking its limits. |

### Restore DNS

[`fix-dns.sh`](fix-dns.sh) accepts an interface followed by two DNS servers.
The table shows its defaults. Substitute your interface and network's DNS
servers, especially if you rely on internal hostnames.

The script enables `systemd-resolved`, points `/etc/resolv.conf` at its stub
resolver and routes DNS queries through the selected interface using `~.`.
Review `resolvectl status` and check a hostname you use. The script can
finish even if its test lookup fails.

### Enable real-time scheduling

[`real_time_grp.sh`](real_time_grp.sh) adds the current user to `realtime`
and writes `/etc/security/limits.d/99-realtime.conf`. The limits apply to
every member of that group. After rebooting, run `ulimit -r` and `ulimit -l`
in a new shell. Expect `99` and `unlimited`, respectively.

### Tune the Ethernet adapter

> [!WARNING]
> [`transport_scoket_tune.sh`](transport_scoket_tune.sh) targets `enp5s0f0np0`
> with an RX and TX ring size of `8160`. Check your interface with `ip link`
> and its limits with `ethtool -g <interface>`. Edit `IFACE` and `RING_SIZE`
> in the script to match your hardware before answering `y`.

The script sets both ring sizes, enables transmit and receive pause frames,
and disables GRO, GSO and TSO. Check the results with `ethtool -g`,
`ethtool -a` and `ethtool -k`, each followed by the interface name.

## Repository structure

```text
NearRT-RIC/
├── install.sh    # Run all seven deployment steps
├── setup-oran-access.sh # Enroll local users after deployment
├── ric-dep/      # O-RAN SC deployment scripts and Helm charts (Git submodule)
├── nginx.sh      # Configure NGINX and authentication
├── kubernetes.sh # Provision Kubernetes and its add-ons
├── fix-dns.sh    # Restore DNS if setup disrupts name resolution
├── real_time_grp.sh # Configure real-time scheduling and memory limits
├── transport_scoket_tune.sh # Tune Intel X710 Ethernet settings
├── get-env.sh    # Display and export RIC service endpoints
└── install_common_templates_to_helm.sh # Install common Helm templates
```

## Deployment output

![get-env](../outputs/get-env.png)

![ric-deploy](../outputs/ric-j-release-deployment.png)

Detailed documentation will be updated at [project page](https://wings-uhm.github.io/Web/2025/10/01/oran/).
