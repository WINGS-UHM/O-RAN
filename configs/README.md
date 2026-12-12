# n78 uplink sensing

Both pairs use the same 5G SA cell with **14 full uplink slots per 10 ms frame**. The OpenISAC-Edge gNB publishes PUSCH channel estimates on `tcp://127.0.0.1:5556`.

| Link | OCUDU gNB | srsUE |
| --- | --- | --- |
| ZeroMQ on one host | [gnb_n78_zmq.yml](gnb_n78_zmq.yml) | [ue_n78_zmq.conf](ue_n78_zmq.conf) |
| UHD with shared timing | [gnb_n78_uhd_x310.yml](gnb_n78_uhd_x310.yml) | [ue_n78_uhd_b200.conf](ue_n78_uhd_b200.conf) |

## TDD frame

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

## Run one pair

Use the OpenISAC-Edge gNB and an n78-capable build of srsUE. The gNB binds to `10.53.1.1` and expects the AMF at `10.53.1.2:38412`. Both UE files contain the lab subscriber settings for APN `srsapn`. Keep private subscriber keys out of version control.

On the UE host, create the `ue1` network namespace once if it is missing.

```sh
sudo ip netns add ue1
```

From this directory, start the gNB first. Run the matching UE command in another terminal after the gNB connects to the AMF.

| Link | gNB terminal | UE terminal |
| --- | --- | --- |
| ZeroMQ | `gnb -c gnb_n78_zmq.yml` | `sudo srsue ue_n78_zmq.conf` |
| UHD | `gnb -c gnb_n78_uhd_x310.yml` | `sudo srsue ue_n78_uhd_b200.conf` |

ZeroMQ uses loopback port 2000 for downlink and 2001 for uplink. Both profiles use `tun_srsue` inside `ue1`. To generate uplink traffic after the PDU session connects, start `iperf3 -s` in the core container and run the following on the UE host if the UPF gateway is `10.45.1.1`.

```sh
sudo ip netns exec ue1 iperf3 -c 10.45.1.1 -u -b 35M -t 35 -i 1
```

## UHD timing and gain

Feed both radios from the same [10 MHz frequency reference and 1 PPS timing source](https://files.ettus.com/manual/page_sync.html). Both profiles select `clock=external` and `sync=external`. Connect both signals before startup.

| Radio | UHD device family | TX gain | RX gain |
| --- | --- | ---: | ---: |
| [X310](https://files.ettus.com/manual/page_usrp_x3x0.html) gNB | `type=x300` | 25 dB | 31.5 dB |
| [B200](https://files.ettus.com/manual/page_usrp_b200.html) UE | `type=b200` | 89.8 dB | 76 dB |

The X310 master clock runs at 184.32 MHz, eight times the sample rate. If multiple devices of one family are visible, select the X310 with `addr=` or the B200 with `serial=` in `device_args`. The gains are lab starting values. Check them against your RF path before transmitting.
