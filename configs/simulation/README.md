# 5G NR uplink Doppler over ZeroMQ

Each standalone cell pairs an OpenISAC-Edge gNB with one `isacue`. The UE applies a **+2 Hz constant shift** to the uplink after the first PDU session. Uplink noise and static multipath are active from startup. The downlink stays clean.

| Band | Channel | SSB and common SCS | Sample rate | Grid SC | gNB | UE |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| n3 FDD | 20 MHz | 15 kHz | 23.04 MS/s | 36 | [YAML](gnb_n3_20mhz.yml) | [Config](ue_n3_20mhz.conf) |
| n78 TDD | 20 MHz | 30 kHz | 23.04 MS/s | 300 | [YAML](gnb_n78_20mhz.yml) | [Config](ue_n78_20mhz.conf) |
| n257 TDD | 50 MHz | 120 kHz | 61.44 MS/s | 186 | [YAML](gnb_n257_50mhz.yml) | [Config](ue_n257_50mhz.conf) |

## Run a pair

Build the [WINGS-UHM UE on `data_sim`](https://github.com/WINGS-UHM/srsRAN_4G/tree/data_sim) and the [OpenISAC-Edge gNB](https://github.com/OpenISAC-Edge/OpenISAC-Edge). Start the 5G core and check the test subscriber, `srsapn` DNN, AMF address `10.53.1.2` and local gNB address `10.53.1.1`. Create the `ue1` network namespace once with `sudo ip netns add ue1` if needed.

Start the gNB and wait for the AMF connection.

```bash
cd ~/O-RAN/configs/simulation
gnb -c gnb_n78_20mhz.yml
```

Start the UE in another terminal. Change both filenames together to switch bands.

```bash
cd ~/O-RAN/configs/simulation
sudo ~/srsRAN_4G/build/srsue/src/isacue ue_n78_20mhz.conf
```

`isacue` requests a 100% uplink load in `exclusive` mode. It fills grants with MAC padding and discards ordinary uplink IP traffic. The scheduler determines the actual allocation. Use `srsue` with the same profile for ping or iperf. It ignores `data_sim` and applies the same channel effects.

## Inspect the tone

Radio IQ stays on loopback. Each gNB publishes CSI on all IPv4 interfaces at port 5556. Connect locally to `tcp://127.0.0.1:5556`. For local-only CSI access, set `isac.bind_addr` to `127.0.0.1`.

In OpenISAC-CSI, load the matching gNB YAML and select **Grid SC** using the zero-based index above. Use a **4 s** window, **Remove DC**, **Fill missing UL** with a **2.5 ms** limit and the **0.1–6 Hz** view. The complex CSI FFT peaks at **+1.953125 Hz**, the nearest bin to +2 Hz at 0.244140625 Hz spacing. Use radio slot time for offline estimates and account for TDD gaps and frame-counter rollover.

## Uplink channel

- `[channel.ul.hst]` uses `model = constant` and `fd_hz = 2`. This rotates the entire waveform twice per second. A mechanical oscillation at 2 Hz can produce both positive and negative sidebands.
- `[channel.ul.awgn]` uses a −11 dBFS signal reference and a 40 dB SNR setting. The noise power before fading is −51 dBFS. The received SNR varies with the grant and the channel.
- `[channel.ul.fading]` uses `epa0`. Seven fixed paths shape the response across subcarriers. The zero sets the maximum scatterer Doppler to 0 Hz, so these paths add no motion to the tone. The tap powers and delays are a generic test profile. They do not model a specific RIS geometry or a measured one-metre link.

For an ideal tone, disable only the AWGN and fading sections. For a stationary multipath reference, disable only `[channel.ul.hst]`. See the [NR channel guide](https://github.com/WINGS-UHM/srsRAN_4G/blob/data_sim/srsue/nr-doppler.md) for the other Doppler models.
