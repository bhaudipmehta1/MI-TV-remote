# Mi Pro TV Remote

A four-screen Android TV remote with Remote, Control, Mirroring, and Settings tabs.
Wi-Fi uses Android TV's remote protocol; Bluetooth HID remains available offline.

## Connections

- Scan from the Remote status pill or **Settings → Scan & Connect TV (Wi-Fi)**.
- Wi-Fi discovery combines Android NSD/mDNS with certificate-only probes across
  the local `/24` subnet. Certificate probing does not display a pairing code.
- Pair a TV once with its six-character on-screen code. The app saves a permanent
  client identity and each TV's certificate fingerprint for silent reconnects,
  including when DHCP changes the TV's IP address.
- Bluetooth HID can be set up from Settings and does not require Wi-Fi.

## Build

GitHub Actions builds the release APK on pushes to `main` or `master`, or on a
manual workflow dispatch. Download `app-release.apk` from the workflow's
`mi-pro-tv-remote-apk` artifact.
