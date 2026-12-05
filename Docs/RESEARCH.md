# Sony MDR protocol notes

The WH-1000XM5 has a Bluetooth Classic control channel alongside its system audio profiles. macOS handles pairing and audio routing. This app opens the headset’s settings channel only after macOS reports that the headset is already connected. [Apple IOBluetooth API](https://developer.apple.com/documentation/IOBluetooth/IOBluetoothDevice)

## Framing and readback

- The WH profile uses MDR v2 service `956C7B26-D49A-4BA8-B03F-B17D393CB6E2`. SDP supplies the RFCOMM channel.
- A frame contains `3E | kind | sequence | length | payload | checksum | 3C`. Length is four-byte big endian. Escape reserved bytes `3C–3E` inside the frame. The checksum is the wrapping sum of the unescaped header and payload.
- Frame kinds `01`, `0C`, and `0E` carry ACKs, settings, and extended-table messages. Opcode values can overlap across tables.
- Send `00 00` and wait for the MDR v2 response before probing settings. The session queues one request at a time. A transport acknowledgement confirms delivery. Setting changes require readback or a command-specific result.
- The macOS connection check limits unintended reconnects. A headset can still disconnect between that check and the RFCOMM call.

## Model-specific behavior

The app recognizes WH-1000XM5 and WH-1000XM5SA Bluetooth names and requires the MDR v2 handshake. Controls appear once the headset reports the matching settings. The [compatibility matrix](COMPATIBILITY.md) records which writes passed on hardware.

| Control | Protocol detail |
| --- | --- |
| ANC and Ambient Sound | Type `17` carries the combined mode, ambient level, and Focus on Voice state. Send the reported values for fields you are preserving. |
| EQ | The WH layout carries five bands and Clear Bass. Preset and custom writes share the EQ command. |
| Touch panel and multipoint on/off | The firmware advertises general-setting slots. Read their capability labels before using a slot. The headset may ask for confirmation and reconnect. |
| Multipoint source switching | The extended table supplies the host list and a separate playback-source operation. Keep the transport ACK separate from the source-change result. |
| Play, pause, and track changes | The headset controls the active audio host. Track controls are hidden during calls. |

## References

- [aecca/sound-connect](https://github.com/aecca/sound-connect/tree/31e46e7/crates/core/src/drivers/sony) publishes Sony framing, commands, and captured-frame examples for firmware 2.4.1. The app bundle includes its [MIT notice](../Resources/SONY-PROTOCOL-LICENSE.txt).
- [SonyHeadphonesClient](https://github.com/mos9527/SonyHeadphonesClient/blob/40f6d29/docs/device-support/WH-1000XM5.md) documents the XM5 protocol and playback commands.
- [omarchy-sony-xm5](https://github.com/enxy0/omarchy-sony-xm5/tree/34ef5c3/daemon/src) documents general-setting discovery and extended-table source switching.
- [Gadgetbridge](https://gadgetbridge.org/gadgets/headphones/sony/#wh-1000xm5) records partial support on WH-1000XM5 firmware 1.1.3.
- [Sony’s WH-1000XM5 help guide](https://helpguide.sony.net/mdr/wh1000xm5/v1/en/contents/TP1000534533.html) lists the controls available in Sound Connect.

[Galaxy Buds Manager](https://github.com/heyaaakash/galaxy-buds-manager/tree/7662e2f) informed the menu-bar layout, the model-specific command path, and the CLI release workflow. Its Samsung wire format uses different frame markers and a CRC-16/CCITT checksum.
