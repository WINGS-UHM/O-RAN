# n78 and n257 uplink sensing

Choose one matching [OpenISAC-Edge](https://github.com/OpenISAC-Edge/OpenISAC-Edge) gNB and [srsUE](https://github.com/WINGS-UHM/srsRAN_4G/tree/5g_ue_support) pair. Both bands use a single 5G SA TDD carrier, one receive port and one transmit layer. The gNB publishes channel estimates when the UE transmits on PUSCH.

| Band and link | OCUDU gNB | srsUE | ISAC publisher |
| --- | --- | --- | --- |
| n78 ZeroMQ | [gnb_n78_zmq.yml](gnb_n78_zmq.yml) | [ue_n78_zmq.conf](ue_n78_zmq.conf) | `tcp://127.0.0.1:5556` |
| n78 UHD | [gnb_n78_uhd_x310.yml](gnb_n78_uhd_x310.yml) | [ue_n78_uhd_b200.conf](ue_n78_uhd_b200.conf) | `tcp://127.0.0.1:5556` |
| n257 ZeroMQ | [gnb_n257_zmq.yml](gnb_n257_zmq.yml) | [ue_n257_zmq.conf](ue_n257_zmq.conf) | `tcp://127.0.0.1:5557` |
| n257 UHD with converters | [gnb_n257_uhd_x310.yml](gnb_n257_uhd_x310.yml) | [ue_n257_uhd_b200.conf](ue_n257_uhd_b200.conf) | `tcp://127.0.0.1:5557` |

## TDD frame

The **n78** profiles provide **14 full uplink slots per 10 ms frame**.

![A 10 ms n78 frame contains two identical 5 ms periods. Each has two downlink slots, one special slot and seven uplink slots. The special slot has eight downlink and six flexible symbols.](../outputs/n78-tdd-frame.svg)

At 30 kHz subcarrier spacing, each slot lasts 0.5 ms. The gNB broadcasts the TDD configuration in SIB1 and srsUE follows it automatically. Edit `cell_cfg.tdd_ul_dl_cfg` on the gNB to change the split. Its `dl_ul_tx_period` value of `10` counts slots, so the `DDSUUUUUUU` pattern repeats every 5 ms.

For sensing, look for uplink grants in **slots 3–9 and 13–19**. A PUSCH transmission requires uplink traffic and a grant. Use the ISAC header's `slot` field to time the captures. Even with every uplink slot occupied, the interval between the starts of slots 9 and 13 is 2 ms.

| Cell setting | Value |
| --- | --- |
| Carrier | n78 TDD, 3549.99 MHz, NR-ARFCN 636666 |
| Synchronization block | SSB ARFCN 636384, 30 kHz SCS |
| Grid | 20 MHz, 51 PRBs, 30 kHz SCS, 23.04 MS/s |
| Cell identity | PLMN `00101`, TAC 7, PCI 1 |
| Sensing | One receive port and one transmit layer |

## n257 TDD frame

The **50 MHz n257** cell uses NR-ARFCN **2079163** (27,999.84 MHz), a 120 kHz Case D SSB and 120 kHz common subcarrier spacing. There are eight slots per millisecond and **56 full uplink slots per 10 ms frame**. The UE learns the split from SIB1.

![The n257 frame has eight groups of ten slots. Each group has two downlink slots, a special slot with eight downlink and six flexible symbols, and seven uplink slots.](../outputs/n257-tdd-frame.svg)

Each `DDSUUUUUUU` period spans ten slots, nominally 1.25 ms. With zero-based numbering, the full uplink slots are **3–9, 13–19, 23–29, 33–39, 43–49, 53–59, 63–69 and 73–79**. For sensing, use the slot number in the ISAC messages. A grant and uplink data are required for each PUSCH observation. The scheduler can leave slots idle.

Filter the ISAC stream by the UE's C-RNTI as well as the slot. Find it in the UE's `Random Access Complete` line. With an artificial 24- or 64-sample uplink delay at 61.44 MS/s, the gNB occasionally detected a second, weak preamble. It allocated a temporary RNTI for which no UE sent Msg3. The resulting failed CRCs and channel estimates for that unused grant should be excluded from sensing data.

The gNB uses B4 PRACH index 112 and zero-correlation zone 13. Four contention-based preambles share one root, allowing more timing margin for the converter path. At 50 MHz the preamble occupies PRBs 10–21. The small single-UE PUCCH resource sets leave room at the centre of the 32-PRB grid for random access.

If you change the PRACH index, check that all its occasions fall in uplink slots. At 50 MHz the OpenISAC-Edge gNB accepted **112, 114, 116–118, 121–122, 124–128 and 135–136** with this TDD pattern. All fourteen passed a ZeroMQ data session. The other B4 indices in 112–143 require a different slot split.

### Wider n257 ZeroMQ cells

These four grids established IPv4 PDU sessions and exchanged traffic with Open5GS in a sample-paced ZeroMQ test with virtual TUN endpoints. The gNB also published ISAC channel estimates. The rates below describe the I/Q streams. Real-time operation on USRPs still needs verification.

| Width (MHz) | PRBs | Rate (MS/s) | UE `base_srate` | SSB ARFCN | PRACH start PRB |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 50 | 32 | 61.44 | 61440000 | 2079163 | 10 |
| 100 | 66 | 122.88 | 122880000 | 2078875 | 27 |
| 200 | 132 | 245.76 | 245760000 | 2078011 | 60 |
| 400 | 264 | 491.52 | 491520000 | 2076283 | 126 |

Keep `dl_arfcn` and `dl_nr_arfcn` at 2079163. Work on copies of the ZeroMQ pair.

1. On the gNB set `cell_cfg.channel_bandwidth_MHz`, `cell_cfg.prach.prach_frequency_start` and `ru_sdr.srate` in MS/s.
2. On the UE set `[rat.nr]` `channel_bandwidth_mhz` and set `ssb_nr_arfcn = 0` to search the carrier, or pin the SSB ARFCN in the table.
3. Under `[rf]` set both `srate` and the `base_srate` inside `device_args` in samples per second. For example, use `122.88e6` and `122880000` for 100 MHz.

## Run one pair

Build srsUE from the [`5g_ue_support` branch](https://github.com/WINGS-UHM/srsRAN_4G/tree/5g_ue_support#install-on-ubuntu) for n257. The gNB binds to `10.53.1.1` and expects the AMF at `10.53.1.2:38412`. Check the core network settings for PLMN `00101`, TAC 7, SST 1 and APN `srsapn`. The profiles share one public lab subscriber and one network namespace. Run one pair at a time. Keep private subscriber keys out of version control.

On the UE host, create the `ue1` network namespace once if it is missing.

```sh
sudo ip netns add ue1
```

From this directory, start the gNB first. Run the matching UE command in another terminal after the gNB connects to the AMF.

| Link | gNB terminal | UE terminal |
| --- | --- | --- |
| n78 ZeroMQ | `gnb -c gnb_n78_zmq.yml` | `sudo srsue ue_n78_zmq.conf` |
| n78 UHD | `gnb -c gnb_n78_uhd_x310.yml` | `sudo srsue ue_n78_uhd_b200.conf` |
| n257 ZeroMQ | `gnb -c gnb_n257_zmq.yml` | `sudo srsue ue_n257_zmq.conf` |
| n257 UHD | `gnb -c gnb_n257_uhd_x310.yml` | `sudo srsue ue_n257_uhd_b200.conf` |

ZeroMQ uses loopback ports 2000 and 2001 for n78 downlink and uplink, and 25700 and 25701 for n257. After `PDU Session Establishment successful`, check the UE address with `sudo ip netns exec ue1 ip addr show tun_srsue`. To generate uplink traffic, start `iperf3 -s` in the core container and run the following on the UE host if the UPF gateway is `10.45.1.1`. The bitrate is the offered load.

```sh
sudo ip netns exec ue1 iperf3 -c 10.45.1.1 -u -b 35M -t 35 -i 1
```

## UHD timing and gain

Feed both radios from the same [10 MHz frequency reference and 1 PPS timing source](https://files.ettus.com/manual/page_sync.html). Both profiles select `clock=external` and `sync=external`. Connect both signals before startup.

| Radio | UHD device family | TX gain | RX gain |
| --- | --- | ---: | ---: |
| n78 [X310](https://files.ettus.com/manual/page_usrp_x3x0.html) gNB | `type=x300` | 25 dB | 31.5 dB |
| n78 [B200](https://files.ettus.com/manual/page_usrp_b200.html) UE | `type=b200` | 89.8 dB | 76 dB |
| n257 X310 gNB | `type=x300` | 0 dB | 31.5 dB |
| n257 B200 UE | `type=b200` | 10 dB | 40 dB |

The X310 master clock runs at 184.32 MHz, eight times the n78 sample rate and three times the n257 rate. If multiple devices of one family are visible, select the X310 with `addr=` or the B200 with `serial=` in `device_args`. The gains are lab starting values. Check them against your RF path before transmitting.

### n257 with external converters

The UHD pair assumes **non-inverting conversion with a 24.5 GHz LO**. Both radios tune to **3499.84 MHz** for a logical carrier at **27,999.84 MHz**. Use converters and an X310 daughterboard that cover the intended frequencies and bandwidth. Keep the n257 ARFCNs unchanged when adapting the intermediate frequency (IF).

| Path | gNB under `ru_sdr` | UE under `[rf]` |
| --- | --- | --- |
| Downlink | `dl_freq_Hz: 3499840000` (TX) | `dl_freq_Hz = 3499840000` (RX) |
| Uplink | `ul_freq_Hz: 3499840000` (RX) | `ul_freq_Hz = 3499840000` (TX) |

Use a high-throughput X310 link such as 10 Gigabit Ethernet and USB 3 for the B200. The B200 profile uses a 61.44 MHz master clock, burst transmission and [8-bit I/Q transport](https://files.ettus.com/manual/page_configuration.html) to reduce USB load. This trades sample precision for bandwidth. Check [device and host limits](https://kb.ettus.com/About_USRP_Bandwidths_and_Sampling_Rates), underruns, overruns and late events at 61.44 MS/s before relying on the measurements. The IF settings were exercised over ZeroMQ. The physical converter chain and radio timing still require a bench test.

At 61.44 MS/s, srsUE estimates the B200 transmit timing when `time_adv_nsamples = auto`. This rate has no device-specific calibration in the driver. If SIB1 decodes but random access stalls, check the gNB PRACH log for the transmitted preamble and its timing. Calibrate the radio and converter delays before adjusting `time_adv_nsamples`.
