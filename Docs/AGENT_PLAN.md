# Hardware test plan

Run `./test.sh` and the demo checks in the [CLI guide](CLI.md) before changing the Bluetooth path.

1. Start with a read-only probe. Record the model, firmware, macOS build, and architecture. Check launch, Bluetooth permission, connection after launch, sleep and wake, and coexistence with Sony Sound Connect.
2. Save the starting value before testing a write. Change one setting, check headset readback or behavior, and restore the original. Prioritize the controls marked for live write coverage in the [compatibility matrix](COMPATIBILITY.md).
3. Test a second firmware version, a physical Intel Mac, and macOS Ventura. Confirm behavior on a WH-1000XM5SA before marking that variant verified.
4. Pin protocol references and distinguish captured packet examples from constructed fixtures. Keep model, firmware, and expected response with each example. Remove addresses and host names before sharing a capture.
5. Follow the [release checklist](RELEASING.md) after tests pass.
