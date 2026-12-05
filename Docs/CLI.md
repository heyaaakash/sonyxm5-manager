# Command-line guide

The installed app bundle gives macOS a stable identity for Bluetooth permission. If the menu-bar app is already running, quit it before a live CLI check so the two sessions do not compete for the control channel.

```sh
open -n -W --stdout /tmp/xm5-status.json --stderr /tmp/xm5-error.log \
  "/Applications/Sony XM5 Manager.app" --args --probe
cat /tmp/xm5-status.json /tmp/xm5-error.log
```

The probe reads headset settings and prints JSON. It omits Bluetooth addresses and connected-host names. Substitute the argument after `--args` to run another command.

| Argument | Effect |
| --- | --- |
| `--paired` | List recognized headphones and their macOS connection state. |
| `--probe` | Read firmware, battery, codec, settings, and connected-host count. |
| `--verify-controls` | Check noise modes, EQ presets, and Speak-to-Chat, then restore the starting values. |
| `--verify-touch-lock`, `--verify-volume`, `--verify-voice-guidance` | Try a reversible change to the named setting. |
| `--verify-connection-priority`, `--verify-playback` | Check connection priority or play/pause, then restore the starting state. |
| `--verify-multipoint` | Switch between two connected audio hosts and restore the original source. Start playback on one host first. |
| `--touch-panel on\|off`, `--multipoint on\|off` | Apply and read back the requested setting. The headset may reconnect. |

Use `--demo` for the interface, `--demo-probe` for a simulated read, or `--demo-verify` and `--demo-verify-new` for simulated writes. Run `swift run SonyXM5Manager --help` from a checkout to list the supported arguments.
