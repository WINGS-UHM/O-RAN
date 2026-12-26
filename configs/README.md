# 5G NR uplink sensing

## Recommended gNB and UE software

- **gNB** — Use [OpenISAC-Edge](https://github.com/OpenISAC-Edge/OpenISAC-Edge), our OCUDU fork for integrated sensing and communication (ISAC). Follow the [OCUDU installation guide](https://docs.ocudu.org/user_manual/installation/) with the fork's `isac_branch` as the source. This branch supports the `isac` settings in the gNB profiles and streams uplink channel state information (CSI).
- **UE** — Use [WINGS-UHM/srsRAN_4G](https://github.com/WINGS-UHM/srsRAN_4G). Follow the fork’s [Ubuntu installation instructions](https://github.com/WINGS-UHM/srsRAN_4G#install-on-ubuntu) to build srsUE with our n78 and n257 extensions.

[Upstream srsUE](https://docs.srsran.com/projects/project/en/latest/tutorials/source/srsUE/source/index.html#limitations)
supports 5G SA on FDD bands with 15 kHz subcarrier spacing and up to 20 MHz
of bandwidth. Only the **n3 FDD, 20 MHz** profile below fits those limits.
The **n78** and **n257** profiles use TDD with 30 kHz and 120 kHz spacing,
respectively.

## Choose a configuration pair

Each pair uses one 5G SA carrier, one receive port and one transmit layer.
The n3 band folder uses UHD. The n78 and n257 `_zmq` examples use ZeroMQ.
For a +2 Hz uplink tone with noise and static multipath on all three bands, use the [ZeroMQ Doppler profiles](simulation/) with [`isacue` on `data_sim`](https://github.com/WINGS-UHM/srsRAN_4G/tree/data_sim).

| Band              | Channel widths (MHz)                            | Common and SSB spacing | ZeroMQ I/Q ports (DL / UL) |
| ----------------- | ----------------------------------------------- | ---------------------- | -------------------------- |
| [n3 FDD](n3/)     | 20                                              | 15 kHz                 | 3000 / 3001 (simulation)   |
| [n78 TDD](n78/)   | 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100 | 30 kHz                 | 2000 / 2001                |
| [n257 TDD](n257/) | 50, 100, 200, 400                               | 120 kHz                | 25700 / 25701              |

## Run one pair

Start the core first. The profiles use gNB address `10.53.1.1`, AMF `10.53.1.2:38412`, PLMN `00101`, TAC 7, SST 1 and APN `srsapn`. Use the example subscriber only on an isolated test network. Create the UE namespace once with `sudo ip netns add ue1` if it is missing.

From this directory, run the gNB in one terminal. Once it connects to the AMF, start the matching UE in a second terminal.

| Cell                   | gNB terminal                   | UE terminal                        |
| ---------------------- | ------------------------------ | ---------------------------------- |
| n3 · 20 MHz · UHD      | `gnb -c n3/gnb_n3_20mhz.yml`   | `sudo srsue n3/ue_n3_20mhz.conf`   |
| n78 · 20 MHz · ZeroMQ  | `gnb -c gnb_n78_zmq.yml`       | `sudo srsue ue_n78_zmq.conf`       |
| n257 · 50 MHz · ZeroMQ | `gnb -c gnb_n257_zmq.yml`      | `sudo srsue ue_n257_zmq.conf`      |
| n78 · 30 MHz · ZeroMQ  | `gnb -c n78/gnb_n78_30mhz.yml` | `sudo srsue n78/ue_n78_30mhz.conf` |

For **n78 at 20 MHz over ZeroMQ**, use [`gnb_n78_zmq.yml`](gnb_n78_zmq.yml)
and [`ue_n78_zmq.conf`](ue_n78_zmq.conf) together. When using files from a
band folder, check that the gNB's `ru_sdr.device_driver` and the UE's
`[rf]` setting `device_name` both select `uhd` or both select `zmq`.

For another bandwidth, choose the gNB and UE files with the same MHz suffix in the band folder. For USRP operation, check [UHD timing and gain](#uhd-timing-and-gain) before starting either radio.

## Capture uplink CSI

Every gNB publishes on **`0.0.0.0:5556`**. This listens on all IPv4 interfaces, so run one pair per host at a time. Connect the [ISAC capture tool](https://github.com/OpenISAC-Edge/OpenISAC-Edge/tree/isac_branch/utils/isac) to `tcp://127.0.0.1:5556` locally or `tcp://<gNB-LAN-IP>:5556` from another lab PC. Set `isac.bind_addr` to `127.0.0.1` for local access only. ZeroMQ radio I/Q stays on loopback.

All nine gNB PCAP switches are `false` and UE capture is off. ISAC and text logging are independent of PCAP. After the UE establishes a PDU session, start `iperf3 -s` in the core container. This example requests 35 Mbit/s of uplink traffic from the UE host for the n78 20 MHz ZeroMQ pair.

```sh
sudo ip netns exec ue1 iperf3 -c 10.45.1.1 -u -b 35M -t 35 -i 1
```

## UHD timing and gain

The [n3 pair](n3/) already selects UHD. For [n78](n78/) and [n257](n257/), use the files in the band folders. The two ZeroMQ pairs in this directory omit the UHD blocks.

1. Copy the matching n78 or n257 files. In the gNB's `ru_sdr` and the UE's `[rf]`, comment out the four settings below `# ZeroMQ`.
2. Uncomment the settings in the `# UHD (...)` block in both files. Stop at the blank line before `# Optional UHD troubleshooting` in the UE file. Keep the headings commented, preserve YAML indentation and leave the shared `srate` active.
3. For n257, check the [converter frequencies](n257/README.md#frequency-conversion) at both ends.

For all UHD pairs, connect both radios to a shared 10 MHz clock and 1 PPS reference. Set `addr=` or `serial=` in `device_args` as needed and adjust gains for your RF path. Check the FPGA image, RF bandwidth and host link for the selected sample rate in the [B200](https://files.ettus.com/manual/page_usrp_b200.html), [X310](https://files.ettus.com/manual/page_usrp_x3x0.html) or [X410](https://files.ettus.com/manual/page_usrp_x4xx.html) manual.

### srsUE streaming defaults

Leave the optional lines under `[rf]` commented for the first run. With UHD, srsUE defaults to continuous transmission (`continuous_tx = auto`) and 16-bit I and Q samples (`otw_format=sc16`) between the host and radio.

> [!WARNING]
> If the UE repeatedly reports underflows (`U`), late events (`L`) or overflows (`O`), test one change at a time in a copy of the UE file. Compare the counters at the same traffic load and remove the override if it does not help.

| Symptom                                     | Optional change                                                                                                                   | Trade-off                                                                                                                                                      |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| TX underflows or late events on n78 or n257 | Uncomment `continuous_tx = no`.                                                                                                   | Burst mode skips zero samples in idle slots. Each new burst must still start on time.                                                                          |
| B200/B210 USB throughput limits             | Comment out the active UHD `device_args` line and uncomment the one ending in `otw_format=sc8`. Keep any custom device arguments. | This halves the I/Q payload in both directions at the same sample rate. The lower precision reduces dynamic range, so check CSI quality as well as throughput. |

<a name="tdd-frame"></a>
<a name="n257-tdd-frame"></a>

## Frame timing

All three bands use 10 ms frames. [n3 FDD](n3/README.md#fdd-frame) can carry downlink and uplink simultaneously on separate frequencies. Each TDD carrier alternates between directions. [n78](n78/README.md#tdd-frame) has 14 full uplink slots per frame and [n257](n257/README.md#tdd-frame) has 56.

The band diagrams show when the UE can transmit. For CSI reconstruction, use the ISAC stream’s `slot` (combined frame and slot counter) and `rnti` fields to identify actual PUSCH observations for each UE.
