# n78 · NR TDD at 30 kHz

All pairs use **3549.99 MHz** (NR-ARFCN `636666`) for downlink and uplink. The common grid and the synchronization signal block (SSB) both use 30 kHz subcarrier spacing. The frame timing stays the same across all 12 bandwidths.

## TDD frame

Each 10 ms frame has 20 slots of 0.5 ms. The gNB repeats `DDSUUUUUUU` twice, once every 5 ms. This gives **14 full uplink slots** per frame.

![n78 frame with downlink slots 0–1 and 10–11, special slots 2 and 12, and uplink slots 3–9 and 13–19](../../outputs/n78-tdd-frame.svg)

In `cell_cfg.tdd_ul_dl_cfg`, `dl_ul_tx_period` counts **10 slots**. The gNB assigns two full downlink slots (**D**), one special slot (**S**) and seven full uplink slots (**U**). In each special slot, symbols 0–7 are downlink and 8–13 are flexible. The gNB reserves zero uplink symbols there. srsUE reads this pattern from SIB1.

For uplink CSI, consecutive slots within a run start 0.5 ms apart. From slot 9 to slot 13 the interval is 2 ms. Keep this gap when reconstructing the time axis, even if the UE transmits in every available uplink slot.

## Bandwidth pairs

ZeroMQ uses loopback ports `2000` for downlink and `2001` for uplink. Each row lists the sample rate in the files and the radios in their commented UHD settings.

|  MHz | PRBs |   MS/s | SSB NR-ARFCN | UHD gNB / UE | Files                                                |
| ---: | ---: | -----: | -----------: | ------------ | ---------------------------------------------------- |
|   10 |   24 |  15.36 |       636672 | X310 / B200  | [gNB](gnb_n78_10mhz.yml) · [UE](ue_n78_10mhz.conf)   |
|   15 |   38 |  15.36 |       636480 | X310 / B200  | [gNB](gnb_n78_15mhz.yml) · [UE](ue_n78_15mhz.conf)   |
|   20 |   51 |  23.04 |       636384 | X310 / B200  | [gNB](gnb_n78_20mhz.yml) · [UE](ue_n78_20mhz.conf)   |
|   25 |   65 |  30.72 |       636192 | X310 / B200  | [gNB](gnb_n78_25mhz.yml) · [UE](ue_n78_25mhz.conf)   |
|   30 |   78 |  30.72 |       636000 | X310 / B200  | [gNB](gnb_n78_30mhz.yml) · [UE](ue_n78_30mhz.conf)   |
|   40 |  106 |  46.08 |       635712 | X310 / B200  | [gNB](gnb_n78_40mhz.yml) · [UE](ue_n78_40mhz.conf)   |
|   50 |  133 |  61.44 |       635328 | X310 / B200  | [gNB](gnb_n78_50mhz.yml) · [UE](ue_n78_50mhz.conf)   |
|   60 |  162 |  61.44 |       635328 | X310 / X310  | [gNB](gnb_n78_60mhz.yml) · [UE](ue_n78_60mhz.conf)   |
|   70 |  189 |  92.16 |       634944 | X310 / X310  | [gNB](gnb_n78_70mhz.yml) · [UE](ue_n78_70mhz.conf)   |
|   80 |  217 |  92.16 |       634656 | X310 / X310  | [gNB](gnb_n78_80mhz.yml) · [UE](ue_n78_80mhz.conf)   |
|   90 |  245 |  92.16 |       634272 | X310 / X310  | [gNB](gnb_n78_90mhz.yml) · [UE](ue_n78_90mhz.conf)   |
|  100 |  273 | 122.88 |       633984 | X410 / X410  | [gNB](gnb_n78_100mhz.yml) · [UE](ue_n78_100mhz.conf) |

See [launch commands](../README.md#run-one-pair) and [switching to UHD](../README.md#uhd-timing-and-gain). The B200 examples at 40 and 50 MHz use 46.08 and 61.44 MS/s, respectively. Check USB 3 throughput at the selected rate.

> [!WARNING]
> Start with the [srsUE streaming defaults](../README.md#srsue-streaming-defaults) (`auto` and `sc16`). For repeated TX underflows or late events, try uncommenting `continuous_tx = no` in the UE file. If USB limits B200 throughput, test the alternative `device_args` line with `otw_format=sc8` separately. Keep only one `device_args` line active.
