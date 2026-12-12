# n78 and n257 uplink sensing

Pair the [OpenISAC-Edge gNB](https://github.com/OpenISAC-Edge/OpenISAC-Edge) with [srsUE](https://github.com/WINGS-UHM/srsRAN_4G/tree/5g_ue_support#install-on-ubuntu). Each pair uses one 5G SA TDD carrier, one receive port and one transmit layer. **ZeroMQ is active by default.**

## Run one pair

Start the core first. The lab profiles use gNB address `10.53.1.1`, AMF `10.53.1.2:38412`, PLMN `00101`, TAC 7, SST 1 and APN `srsapn`. Use the example subscriber only on an isolated test network. Create the UE namespace once with `sudo ip netns add ue1` if it is missing.

From this directory, run the gNB in one terminal. Once it connects to the AMF, start the matching UE in a second terminal.

| Cell | gNB terminal | UE terminal |
| --- | --- | --- |
| n78 · 20 MHz | `gnb -c gnb_n78_zmq.yml` | `sudo srsue ue_n78_zmq.conf` |
| n257 · 50 MHz | `gnb -c gnb_n257_zmq.yml` | `sudo srsue ue_n257_zmq.conf` |
| n78 · 30 MHz example | `gnb -c n78/gnb_n78_30mhz.yml` | `sudo srsue n78/ue_n78_30mhz.conf` |

For another bandwidth, choose the two files with the same band and MHz suffix. The gNB and UE already agree on the sample rate, carrier, SSB and I/Q ports.

| Directory | Channel widths (MHz) | Common and SSB spacing | I/Q ports (DL / UL) |
| --- | --- | --- | --- |
| [n78](n78/) | 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100 | 30 kHz | 2000 / 2001 |
| [n257](n257/) | 50, 100, 200, 400 | 120 kHz | 25700 / 25701 |

## Capture uplink CSI

Every gNB publishes on **`0.0.0.0:5556`**. This listens on all IPv4 interfaces, so run one pair per host at a time. Connect the [ISAC capture tool](https://github.com/OpenISAC-Edge/OpenISAC-Edge/tree/isac_branch/utils/isac) to `tcp://127.0.0.1:5556` locally or `tcp://<gNB-LAN-IP>:5556` from another lab PC. Set `isac.bind_addr` to `127.0.0.1` for local access only. ZeroMQ radio I/Q stays on loopback.

All nine gNB PCAP switches are `false` and UE capture is off. ISAC and text logging are independent of PCAP. After the UE establishes a PDU session, start `iperf3 -s` in the core container and generate uplink traffic from the UE host.

```sh
sudo ip netns exec ue1 iperf3 -c 10.45.1.1 -u -b 35M -t 35 -i 1
```

## UHD timing and gain

Each bandwidth pair includes commented USRP settings. The two former standalone pairs are now here.

| Cell | X310 gNB | B200 UE |
| --- | --- | --- |
| n78 · 20 MHz | [gnb_n78_20mhz.yml](n78/gnb_n78_20mhz.yml) | [ue_n78_20mhz.conf](n78/ue_n78_20mhz.conf) |
| n257 · 50 MHz | [gnb_n257_50mhz.yml](n257/gnb_n257_50mhz.yml) | [ue_n257_50mhz.conf](n257/ue_n257_50mhz.conf) |

1. Copy the matching files from [n78](n78/) or [n257](n257/). In the gNB's `ru_sdr` and the UE's `[rf]`, comment out the four settings below `# ZeroMQ`.
2. Uncomment the settings below `# UHD (...)` in both files. Keep the headings commented, preserve YAML indentation and leave the shared `srate` active.
3. Set `addr=` or `serial=` in `device_args` as needed, check the gains and connect a shared 10 MHz clock and 1 PPS reference. Launch both copies as above.

The UHD blocks are starting points for bench testing. They use an [X310](https://files.ettus.com/manual/page_usrp_x3x0.html) gNB and [B200](https://files.ettus.com/manual/page_usrp_b200.html) UE through 50 MHz. Check USB 3 throughput and timing at 61.44 MS/s. The n78 60–90 MHz examples use two X310s. The n78 100 MHz and n257 100–400 MHz examples use two [X410s](https://files.ettus.com/manual/page_usrp_x4xx.html). Check the FPGA image, RF bandwidth and host link for the selected rate.

For **n257**, the UHD blocks assume non-inverting converters with a 24.5 GHz LO. Both radios tune to 3499.84 MHz for a 27999.84 MHz carrier. If the LO changes, update `dl_freq_Hz` and `ul_freq_Hz` on both ends together. Keep the logical NR-ARFCNs unchanged.

## TDD frame

Each ten-slot period is `DDSUUUUUUU`. The special slot has eight downlink and six flexible symbols. srsUE reads the split from SIB1. Only scheduled PUSCH transmissions produce observations for the UE. Use the slot and C-RNTI in the ISAC stream when reconstructing CSI.

**n78** repeats the pattern twice per 10 ms frame, giving **14 full uplink slots**.

![n78 frame with full uplink slots 3–9 and 13–19](../outputs/n78-tdd-frame.svg)

## n257 TDD frame

**n257** repeats the pattern eight times per 10 ms frame, giving **56 full uplink slots**.

![n257 frame with seven full uplink slots in each 1.25 ms period](../outputs/n257-tdd-frame.svg)
