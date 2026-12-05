# Release checklist

1. Update `VERSION`, `Resources/Info.plist`, and `CHANGELOG.md`. Increment the bundle build number in the plist.
2. Run `./test.sh`, then `./build_app.sh`. The build script checks both architectures, verifies the signature and disk image, and runs a simulated control check from the app bundle.
3. Run `shasum -a 256 -c SHA256SUMS.txt` from the version’s `dist/` directory. Run a read-only probe from the signed bundle on a connected headset if one is available.
4. Commit the source, create an annotated `vX.Y.Z` tag, and publish the DMG and `SHA256SUMS.txt` as release assets. Use the matching changelog entry for the release notes.

The default install image is ad-hoc signed and unnotarized. The script accepts `SIGN_IDENTITY` for maintainers who have a signing identity. Certificate-backed signing and notarization require a separate verification step before making either claim in release notes.
