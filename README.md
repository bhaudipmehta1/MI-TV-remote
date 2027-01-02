# Mi Pro TV Remote (Dual-Mode: Wi-Fi + Bluetooth HID)

Ad-free 4-screen remote control app tailored for **Mi Pro TV (Android TV / PatchWall)**.

## Key Features
- **One-Time Pairing (Zero Re-Pairing Prompts):** Stores your permanent mTLS client certificate and paired TV fingerprints. Automatically reconnects on launch/resume and self-heals if your router changes the TV's DHCP IP.
- **Same-Wi-Fi Auto Scanner:** Combines native Android NSD (`_androidtvremote2._tcp`) with parallel LAN subnet probing (`6466`/`6467`) so your Mi TV is found reliably.
- **Bluetooth HID Fallback (No Wi-Fi Needed):** Composite Consumer + Keyboard HID descriptor lets you navigate, adjust volume, use the numpad, and type text over Bluetooth even on mobile data.
- **4 Screens:** Remote (glowing gradient D-pad), Control (numpad, media, TV keyboard, app shortcuts / color keys), Mirroring (native Cast + local LAN media sharing), and Settings.
