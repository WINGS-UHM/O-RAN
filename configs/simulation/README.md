# NR Doppler simulation over ZeroMQ

Choose **one** gNB and UE pair. All three use a 10 mm peak displacement along the link at 2 Hz. The uplink effect starts after the first PDU session. The downlink stays clean by default.

| Band | Channel | SSB and common SCS | Sample rate | Peak UL Doppler | gNB | UE |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| n3 FDD | 20 MHz | 15 kHz | 23.04 MS/s | 0.7325 Hz | [YAML](gnb_n3_20mhz.yml) | [Config](ue_n3_20mhz.conf) |
| n78 TDD | 20 MHz | 30 kHz | 23.04 MS/s | 1.4880 Hz | [YAML](gnb_n78_20mhz.yml) | [Config](ue_n78_20mhz.conf) |
| n257 TDD | 50 MHz | 120 kHz | 61.44 MS/s | 11.7367 Hz | [YAML](gnb_n257_50mhz.yml) | [Config](ue_n257_50mhz.conf) |

## Run a pair

Use the local Doppler build of the [WINGS-UHM UE](https://github.com/WINGS-UHM/srsRAN_4G) on `data_sim` and the [OpenISAC-Edge gNB](https://github.com/OpenISAC-Edge/OpenISAC-Edge). Start your 5G core and check the test subscriber, `srsapn` DNN, AMF address `10.53.1.2` and local gNB address `10.53.1.1`. Create the `ue1` network namespace once with `sudo ip netns add ue1` if it does not already exist.

Start the gNB in one terminal and wait for the AMF connection.

```bash
cd ~/O-RAN/configs/simulation
gnb -c gnb_n78_20mhz.yml
```

Start the UE in another terminal. Substitute both filenames to change bands.

```bash
cd ~/O-RAN/configs/simulation
sudo ~/srsRAN_4G/build/srsue/src/isacue ue_n78_20mhz.conf
```

`isacue` requests continuous uplink grants with `data_sim = 100` in exclusive mode. It fills scheduled transmissions with MAC padding and drops ordinary uplink IP packets. For ping or iperf, run the local `srsue` executable with the same file. It ignores `data_sim` and still applies Doppler.

## Change the motion

- Set `period_s` to 1 divided by the mechanical oscillation rate in Hz. Each example uses 0.5 s.
- Set `displacement_mm` to the peak excursion from the centre. The carrier determines the peak shift for one-way propagation. For a direct shift, comment out `displacement_mm` and enable the `fd_hz` line. Use `model = constant` for a fixed signed shift.
- To emulate downlink motion, set `enable = true` in both `[channel.dl]` and `[channel.dl.hst]`. To turn off uplink motion, set `enable = false` in `[channel.ul]`. Leave the load settings alone for a stationary reference.
- The other available models are `hst` and `csv`. The local UE guide at `~/srsRAN_4G/srsue/nr-doppler.md` describes both.

Radio IQ stays on loopback. Each gNB publishes CSI on all IPv4 interfaces at port 5556. Connect the [CSI capture tool](https://github.com/OpenISAC-Edge/OpenISAC-Edge/tree/isac_branch/utils/isac) to `tcp://127.0.0.1:5556` locally. Set `isac.bind_addr` to `127.0.0.1` for local-only access. Use radio slot timestamps when measuring Doppler, including TDD gaps and frame counter rollover. Compare the same PRBs and DMRS symbol across captures.
