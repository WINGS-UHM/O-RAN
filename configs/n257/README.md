# n257 · NR TDD at 120 kHz

All pairs use **27,999.84 MHz** (NR-ARFCN `2079163`) for downlink and uplink. The common grid and the Case D synchronization signal block (SSB) both use 120 kHz subcarrier spacing.

## TDD frame

Each 10 ms frame has 80 slots averaging 0.125 ms each. The gNB repeats `DDSUUUUUUU` eight times, once every 1.25 ms. This gives **56 full uplink slots** per frame. The 50 MHz diagram applies to all four bandwidths.

![n257 frame with eight periods, each containing two downlink slots, one special slot and seven uplink slots](../../outputs/n257-tdd-frame.svg)

In `cell_cfg.tdd_ul_dl_cfg`, `dl_ul_tx_period` counts **10 slots**. Within each period, slots 0–1 are downlink (**D**), slot 2 is special (**S**) and slots 3–9 are uplink (**U**). The special slot has eight downlink symbols, six flexible symbols and zero reserved uplink symbols. srsUE reads this pattern from SIB1.

For uplink CSI, the first two runs of available slots are 3–9 and 13–19. The start of slot 13 is 0.5 ms after the start of slot 9. Preserve these gaps and any unscheduled slots when reconstructing the time axis.

## Bandwidth pairs

ZeroMQ uses loopback ports `25700` for downlink and `25701` for uplink. Each row lists the sample rate in the files and the radios in their commented UHD settings.

|  MHz | PRBs |   MS/s | SSB NR-ARFCN | PRACH start (PRB) | UHD gNB / UE | Files                                                  |
| ---: | ---: | -----: | -----------: | ----------------: | ------------ | ------------------------------------------------------ |
|   50 |   32 |  61.44 |      2079163 |                10 | X310 / B200  | [gNB](gnb_n257_50mhz.yml) · [UE](ue_n257_50mhz.conf)   |
|  100 |   66 | 122.88 |      2078875 |                27 | X410 / X410  | [gNB](gnb_n257_100mhz.yml) · [UE](ue_n257_100mhz.conf) |
|  200 |  132 | 245.76 |      2078011 |                60 | X410 / X410  | [gNB](gnb_n257_200mhz.yml) · [UE](ue_n257_200mhz.conf) |
|  400 |  264 | 491.52 |      2076283 |               126 | X410 / X410  | [gNB](gnb_n257_400mhz.yml) · [UE](ue_n257_400mhz.conf) |

The gNB uses PRACH configuration index 112 (B4) with four contention-based preambles per SSB. The `prach_frequency_start` value centers the 12-PRB preamble in each grid.

## Frequency conversion

The UHD examples assume non-inverting converters with a **24.5 GHz** local oscillator. Both radios tune to **3499.84 MHz**. Adding 24,500 MHz gives the 27,999.84 MHz carrier over the air.

If the oscillator frequency changes, set `dl_freq_Hz` and `ul_freq_Hz` to the new intermediate frequency in Hz on both the gNB and UE. Keep the carrier and SSB NR-ARFCNs unchanged. ZeroMQ needs no converter settings.

See [launch commands](../README.md#run-one-pair) and [switching to UHD](../README.md#uhd-timing-and-gain). For the 50 MHz B200 example, check USB 3 throughput and timing at 61.44 MS/s.

> [!WARNING]
> Start with the [srsUE streaming defaults](../README.md#srsue-streaming-defaults) (`auto` and `sc16`). For repeated TX underflows or late events, try uncommenting `continuous_tx = no` in the UE file. If USB limits the 50 MHz B200 setup, test the alternative `device_args` line with `otw_format=sc8` separately. Keep only one `device_args` line active.
