# Contributing

Run `./test.sh` before submitting a change. If you are working on the interface, `./run.sh --demo` opens the real menu-bar panel with simulated device data.

For Bluetooth changes, include the headphone model, firmware, macOS build, and architecture in the pull request. Describe what the headset reported before and after the change. Keep tests for captured packets separate from examples built by hand. Remove device names and addresses before sharing captures.

The Bluetooth transport lives in `Sources/Bluetooth`. Packet framing, command handling, and readback live in `Sources/Protocol`. The menu-bar panel reads headset state and sends requests through the same manager used by the CLI. See the [protocol notes](Docs/RESEARCH.md) before adding commands.

For a hardware report, open an issue with the exact control, expected behavior, and observed result. The [CLI guide](Docs/CLI.md) explains how to collect an anonymized settings read.
