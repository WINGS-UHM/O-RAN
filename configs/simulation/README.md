# 5G NR uplink Doppler over ZeroMQ

Each standalone cell pairs an OpenISAC-Edge gNB with one `isacue`. By default, the UE applies a **+2 Hz constant shift** to the uplink after the first PDU session. Uplink noise and static multipath are active from startup. The downlink stays clean.

| Band | Channel | SSB and common SCS | Sample rate | Grid SC | gNB | UE |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| n3 FDD | 20 MHz | 15 kHz | 23.04 MS/s | 36 | [YAML](gnb_n3_20mhz.yml) | [Config](ue_n3_20mhz.conf) |
| n78 TDD | 20 MHz | 30 kHz | 23.04 MS/s | 36 | [YAML](gnb_n78_20mhz.yml) | [Config](ue_n78_20mhz.conf) |
| n257 TDD | 50 MHz | 120 kHz | 61.44 MS/s | 150 | [YAML](gnb_n257_50mhz.yml) | [Config](ue_n257_50mhz.conf) |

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

## Select an uplink Doppler profile

Each UE file has three alternatives in `[channel.ul.hst]`. **A is active by default.** To switch profiles, comment out all settings in the active block, uncomment the settings in one other block and restart the UE. Leave `enable`, `init_time_s` and `start_on_pdu` in place. The same gNB YAML works for all three profiles.

| Block | Purpose | Expected result in OpenISAC-CSI |
| --- | --- | --- |
| **A** | Check a constant +2 Hz shift | One stationary peak near +2 Hz and a vertical line in the spectrogram. |
| **B** | Simulate an antenna oscillating twice per second with 10 mm peak displacement | Sidebands spaced 2 Hz apart. On n257 the fourth harmonic near ±8 Hz can dominate. Try 2 mm to emphasize ±2 Hz. |
| **C** | Follow a target that reverses direction | One dominant peak sweeps across zero every 4 s and returns to the same point in the cycle every 8 s. |

B and C both use `model = sinusoidal`. In B the UE derives peak Doppler from `displacement_mm`, `period_s` and the uplink carrier. In C, `fd_hz` directly specifies the peak shift. Set only one of `displacement_mm` and `fd_hz`. The UE rotates the entire uplink waveform. This simulates the Doppler of one moving path without adding a separate target echo.

## View the FFT and spectrogram

Radio IQ stays on loopback. Each gNB publishes CSI on all IPv4 interfaces at port 5556. Connect locally to `tcp://127.0.0.1:5556`. For local-only CSI access, set `isac.bind_addr` to `127.0.0.1`.

Load the matching gNB YAML in OpenISAC-CSI. Select **Grid SC** using the zero-based index in the first table. Enable **Fill missing UL** with a **3 ms** limit. Select **CSI FFT / Doppler** for the current spectrum or **Spectrogram** for the last 10 seconds of radio time. Frequency increases to the right, with the newest row at the top.

- **A and B** — Use a **4 s** window and enable **Remove DC**. The nearest bins to ±2 Hz are ±1.953125 Hz. Use the full signed range to see both sides.
- **C** — Use a **0.5 s** window and leave **Remove DC** off to preserve zero crossings. Leave **0.1–6 Hz** unchecked. A longer window spreads the moving peak across more frequencies.

### Moving target on the full signed axis

Each slot contributes one time step to the CSI grid. The slot rate sets the frequency span. The table gives the first and last FFT bin centres for a 0.5 s window, rounded to 0.01 Hz. Block C uses 20% of the full width on every band.

| Band | Slots per 10 ms frame | FFT and spectrogram axis | Configured sweep | Observed peak range in ZeroMQ |
| --- | ---: | ---: | ---: | ---: |
| n3 | 10 | −500 to +498.05 Hz | ±100 Hz | ±99.61 Hz |
| n78 | 20 | −1000 to +998.05 Hz | ±200 Hz | ±199.22 Hz |
| n257 | 80 | −4000 to +3998.05 Hz | ±800 Hz | ±798.83 Hz |

Follow the brightest curved trace and the strongest FFT peak. Weaker parallel traces were also visible in these single-UE captures, especially on n78. Block C applies just one Doppler shift.

The sweep starts after PDU session establishment. On n78 the commanded shift runs through 0, +200, 0, −200 and 0 Hz at two-second intervals. Each FFT summarizes the preceding 0.5 s, so the displayed peak follows the middle of that window. The band-specific shifts give comparable motion on screen and correspond to different physical speeds.

## Noise and multipath

- `[channel.ul.awgn]` uses a −11 dBFS signal reference and a 40 dB SNR setting. The noise power before fading is −51 dBFS. The received SNR varies with the grant and the channel.
- `[channel.ul.fading]` uses `epa0`. Seven fixed paths shape the response across subcarriers. The zero sets the maximum scatterer Doppler to 0 Hz, so these paths add no motion to the tone. The tap powers and delays are a generic test profile. They do not model a specific RIS geometry or a measured one-metre link.

For an ideal tone, disable only the AWGN and fading sections. For a stationary multipath reference, disable only `[channel.ul.hst]`. See the [NR channel guide](https://github.com/WINGS-UHM/srsRAN_4G/blob/data_sim/srsue/nr-doppler.md) for the other Doppler models.
