# n3 · 20 MHz NR FDD

The [X310 gNB](gnb_n3_20mhz.yml) and [B200/B210 UE](ue_n3_20mhz.conf) use **UHD** with a shared 10 MHz reference and 1 PPS. Both use 15 kHz subcarrier spacing for the common grid and the synchronization signal block (SSB).

## FDD frame

The two 20 MHz channels are 95 MHz apart. Read each column vertically to see both directions during the same 1 ms slot. The gNB can schedule downlink and uplink simultaneously in **all ten slots** of a 10 ms frame.

![n3 FDD frame with downlink at 1842.5 MHz and uplink at 1747.5 MHz in parallel across slots 0–9](../../outputs/n3-fdd-frame.svg)

Each slot contains 14 OFDM symbols. FDD has no special slot or direction change, so the gNB omits `tdd_ul_dl_cfg`. For uplink sensing, look for scheduled PUSCH transmissions on **1747.5 MHz**. If the UE skips a slot, the time between CSI observations exceeds 1 ms.

## Radio settings

| Setting           | Downlink · gNB → UE | Uplink · UE → gNB                |
| ----------------- | ------------------- | -------------------------------- |
| Center frequency  | 1842.5 MHz          | 1747.5 MHz                       |
| Carrier NR-ARFCN  | 368500              | 349500 (derived from n3 pairing) |
| Channel bandwidth | 20 MHz              | 20 MHz                           |
| Resource blocks   | 106                 | 106                              |
| Sample rate       | 23.04 MS/s          | 23.04 MS/s                       |
| MCS table         | PDSCH `qam64`       | PUSCH `qam64`                    |

The UE looks for the SSB at NR-ARFCN `368410`. The gNB uses CORESET#0 index 12, SearchSpace#0 index 0 and a common search space with fallback DCI formats for srsUE. The PRACH configuration index is 1.

The 15 kHz srsUE path maintains a continuous transmit stream. Leave `continuous_tx` at `auto` and start with the default `sc16` format. If USB limits throughput, swap the active `device_args` line for the commented alternative ending in `otw_format=sc8`. See [srsUE streaming defaults](../README.md#srsue-streaming-defaults) for the trade-offs.

See [UHD timing and gain](../README.md#uhd-timing-and-gain) and [launch commands](../README.md#run-one-pair) before starting the radios.
