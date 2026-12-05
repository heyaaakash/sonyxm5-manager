# Compatibility

| Target | Evidence |
| --- | --- |
| WH-1000XM5, firmware 2.4.1 | Live reads for battery, firmware, codec, and supported settings. Live changes passed for ANC, Ambient and Off, EQ presets, Speak-to-Chat, touch lock, multipoint on/off and source switching, volume, voice guidance, connection priority, and play/pause. Previous and Next changed the actual track in a disposable playlist. |
| WH-1000XM5SA | Recognized by Bluetooth name. Hardware confirmation pending. |
| macOS 13 or later | Deployment target for both slices. Bluetooth hardware testing took place on Apple Silicon with macOS 27.2.1. The Intel slice passed simulated checks under Rosetta. Older versions and Intel Macs still need live Bluetooth tests. |

The app recognizes the factory Bluetooth names `WH-1000XM5` and `WH-1000XM5SA`. Rename your headset back to its factory name if it does not appear. The WF-1000XM5 earbuds use a separate device profile.

Changing multipoint, touch lock, or connection priority can reconnect the headset. During live multipoint tests, the second audio device needed a manual reconnect after multipoint was turned back on. Connect it again from that device’s Bluetooth settings if needed.

Custom EQ band writes, Speak-to-Chat option writes, DSEE, wear pause, auto power off, and the NC/AMB button cycle still need live write coverage. For packet details and source references, see the [protocol notes](RESEARCH.md).
