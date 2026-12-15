<h1 align="center">O-RAN/AI-RAN Testbed</h1>
<h3 align="center">This Project Display the On-site Open-RAN/AI-RAN Testbed Architecture @ UHM</h3>

---

![last commit](https://img.shields.io/github/last-commit/WINGS-UHM/O-RAN?cacheSeconds=60)
![stars](https://img.shields.io/github/stars/WINGS-UHM/O-RAN?style=social&cacheSeconds=60)
![license](https://img.shields.io/github/license/WINGS-UHM/O-RAN?cacheSeconds=60)


<h2 align="center">✍️✍️ Authors ✍️✍️</h2>
- Xiaochan Xue (Assistant Professor at UH Manoa) <br>
- Saurabh Parkar (Ph.D. Student at UH Manoa) <br>
- Thomas Yang (Master Student at UH Manoa) <br>
- Aris Carlos (Master Student at UH Manoa) <br>
- Ethan Morrell (Master Student at UH Manoa) <br>
- Matthew Matsuo (Master Student at UH Manoa)

<a id="get-started"></a>
<h2 align="center">👇👇 Get Started 👇👇</h2>

Clone the repository.

```bash
git clone --recurse-submodules https://github.com/WINGS-UHM/O-RAN.git
cd O-RAN
```

### Deploy the Near-RT RIC

> [!WARNING]
> **Do not run `./install.sh` with `sudo` or from a root shell.**
> Use a regular account with `sudo` privileges. Running as root can leave
> Kubernetes and Helm files owned by root, causing permission errors for your
> account. The scripts call `sudo` when needed.

From `O-RAN/`, run `./install.sh`, a symbolic link to
[`NearRT-RIC/install.sh`](NearRT-RIC/install.sh). A normal Git clone on Linux
preserves the executable permissions, so you can run it without `chmod +x`.

Replace `METALLB_POOL` with unused addresses reserved on your LAN outside
the DHCP pool. This is the only required setting. `RIC_VERSION` is optional
and defaults to `j` (J-release). Headlamp is enabled by default.

```bash
METALLB_POOL="192.168.50.245-192.168.50.246" RIC_VERSION=j ./install.sh
```

The installer displays the selected release for two seconds before starting.
See the deployment guide to [select a release](NearRT-RIC/Readme.md#install-the-near-rt-ric),
[override host settings](NearRT-RIC/Readme.md#optional) or
[verify the deployment](NearRT-RIC/Readme.md#verify-the-deployment).

After deployment, use the [local user access helper](NearRT-RIC/Readme.md#grant-local-user-access)
to grant Kubernetes and Headlamp access to selected accounts.

### 5G NR uplink sensing

We recommend two forks for the gNB and UE configurations in this repository.

- **gNB** — [OpenISAC-Edge](https://github.com/OpenISAC-Edge/OpenISAC-Edge) (`isac_branch`) is our OCUDU fork. It streams uplink channel state information (CSI) for integrated sensing and communication (ISAC).
- **UE** — Use our [WINGS-UHM/srsRAN_4G fork](https://github.com/WINGS-UHM/srsRAN_4G). Of the 5G SA profiles here, upstream srsUE supports only [n3 FDD at 20 MHz](configs/n3/). Our fork adds support for [n78 TDD](configs/n78/) and [n257 TDD](configs/n257/).

See the [uplink sensing guide](configs/README.md) for installation links,
matching gNB and UE profiles, launch commands and frame diagrams.

<a id="server-specification"></a>
<details>
  <summary><strong>Server Specification</strong></summary>

- **CPU**     : AMD Ryzen 9  
- **GPU**     : NVIDIA RTX 5070 Ti  
- **Memory**  : 64GB  
- **Storage** : 2TB SSD  

</details>

<a id="rf-devices"></a>
<details>
  <summary><strong>RF Devices</strong></summary>

- **SDRs**    : X410 (1), X310 (1), N210 (Multiple), clock (1)  
- **iPass**  
- **Antennas** : Horn antenna, omni, directional, RIS  

</details>


<a id="o-ran-stack"></a>
<details>
  <summary><strong>O-RAN Stack</strong></summary>

1. [Near RT-RIC (i-release)](https://github.com/srsran/oran-sc-ric)
2. [Near RT-RIC (j-release)](https://lf-o-ran-sc.atlassian.net/wiki/spaces/IAT/pages/14516684/Near-RT+RIC+J+Release)
   - Also refer [[Demo](https://zoom.us/rec/play/-crjV6kqiOjdG7zpMyQpj-1xcGV9L08r87hlVSmGhbcaK7KPUGkpkXCHnqdxEe0qzYbt2lKfJT2wX6cP.VjV0IXRtRO90Q7bY?canPlayFromShare=true&from=share_recording_detail&continueMode=true&componentName=rec-play&originRequestUrl=https%3A%2F%2Fzoom.us%2Frec%2Fshare%2FeY2NoHjQE1O4hmKW6dLByTpka6ZJm-QDbtEWu5zHZMg-JzUp30msW2HCZsjGRbFl.q_dm2igKWSBK5LUn), [Deployment Template](https://lf-o-ran-sc.atlassian.net/wiki/spaces/RICP/pages/136839195/RIC+Deployment+Template)] 
3. RAN Stacks
   - [Recommended gNB and UE forks for uplink sensing](#5g-nr-uplink-sensing)
   - [Open5Gs](https://open5gs.org/open5gs/docs/guide/01-quickstart/)
   - [srsRan Project](https://github.com/srsran/srsRAN_project)
   - [OAI 5G Setup](https://hackmd.io/@praveeng/6GMLAB-OAI-5G-SETUP-GUIDE#OAI-5G-SA-Setup-Guide)
   - E2-ORAN Compliant POWDER RAN [[Repo](https://gitlab.flux.utah.edu/powderrenewpublic/srslte-ric), [srslte script](https://gitlab.flux.utah.edu/powder-profiles/oran/-/blob/master/setup-srslte.sh?ref_type=heads)]
4. Some Setup scripts from [POWDER ORAN deployment](https://gitlab.flux.utah.edu/powder-profiles/oran)
5. srsRAN [matlab for furture testings](https://docs.srsran.com/projects/project/en/latest/tutorials/source/matlab/source/index.html)
</details>

<h2 align="center">🔗🔗 Architecture 🔗🔗</h2>

<a id="O-RAN"></a>

  <summary><strong>Open Radio Access Network (O-RAN)</strong></summary>
  
  <p align="center">
    <img src="outputs/Testbed.svg" />
  </p>


  ### Setting

<a id="5G-CN"></a>
<details>
  <summary><strong>5G Core Network (5G CN)</strong></summary>

  ![5G Core Network](outputs/Open5GS.jpg)

  ### 5G Core Network Components

  Open5GS is an open-source implementation of the 5G Core Network, consisting of the following main components:

  #### Control Plane Components
  - **AMF (Access and Mobility Management Function)** 
    - Responsible for access authentication, mobility management, and connection management of user equipment

  - **SMF (Session Management Function)** 
    - Responsible for establishing, managing, and releasing PDU sessions, as well as UPF selection and control

  - **AUSF (Authentication Server Function)** 
    - Responsible for performing authentication for both 3GPP and non-3GPP access

  - **UDM (Unified Data Management)** 
    - Responsible for generating 3GPP authentication credentials, user identification handling, access authorization, etc.

  - **PCF (Policy Control Function)**
    - Responsible for providing policy rules to control network behavior

  - **NRF (Network Repository Function)** 
    - Supports service discovery functionality, enabling network functions to discover each other

  - **NSSF (Network Slice Selection Function)** 
    - Responsible for selecting appropriate network slice instances

  - **BSF (Binding Support Function)** 
    - Used to support policy and charging control in IP Multimedia Subsystem (IMS) scenarios

  - **CHF (Charging Function)** 
    - Responsible for handling charging and billing functions

  #### User Plane Components
  - **UPF (User Plane Function)** 
    - Responsible for packet routing and forwarding, packet inspection, QoS handling, and other user plane related functions

  #### Other Components
  - **NEF (Network Exposure Function)** 
    - Provides secure APIs for third-party applications to access network functions and information

  - **N3IWF (Non-3GPP Interworking Function)** 
    - Supports connectivity of non-3GPP access (e.g., Wi-Fi) to the 5G core network

</details>
 
<a id="whole-architecture"></a>
<details>
  <summary><strong>O-RAN Connection with 5G Core Network</strong></summary>
  
  ![Connection](outputs/O-RAN-Architecture.png)

  How O-RAN Connects to 5G Core Network？ Including the interfaces, protocols, and ports used for each connection.

  #### Connection Overview

  The O-RAN architecture connects to the 5G Core Network through standardized 3GPP interfaces. The main connection points are:

  1. **Control Plane Connection**: O-CU connects to AMF via N2 interface
  2. **User Plane Connection**: O-CU/O-DU connects to UPF via N3 interface
  3. **Service-Based Interface**: O-CU can interact with other Core Network Functions via SBI

  #### Interface Details and Port Configuration


</details>

<h2 align="center">🗓🗓 Milestone 🗓🗓</h2>
