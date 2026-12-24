# Dimwit

A fast, native macOS SwiftUI app for inspecting, controlling, and programming **Lutron RadioRA 3** lighting systems directly over local LEAP TLS — no Windows VM required.

## Highlights

- **Direct Native LEAP Connection** — Built on Apple `Network.framework` with in-memory mTLS (`SecPKCS12Import` using `kSecImportToMemoryOnly`), real-time `/zone/status`, `/area/status`, and button event subscriptions, and instant local caching.
- **Unified Links (`∞`)** — Link things once so edits stay synchronized directly on your RadioRA 3 processor (and keep working even when your Mac is off):
  - **Linked Keypads** — Keep identical keypads across rooms in lockstep.
  - **Linked Buttons** — Share a single lighting behavior across buttons on different keypads.
  - **Linked Lights / Loads** — Pair separate dimmers/circuits so they behave and appear as one combined fixture everywhere, with automatic keypad mismatch detection.
- **True-to-Scale Lutron Faceplates & Engraving** — Interactive, proportionate Sunnata, seeTouch (3B / 6B), Pico (2B / 3BRL / 4B), and Maestro wallplates with per-device finish colors (`White`, `Light Almond`, `Gray`, `Black`) and a Lutron-compliant engraving & icon picker.
- **Living Floor Plan** — Load your own architectural floor plan JSON (`File → Import Floor Plan JSON…`). Rooms glow live with real-time brightness, wallboxes snap cleanly to walls, and clicking any keypad or light highlights every circuit and controlling button.
- **Physical Hardware Locate** — Trigger native RA3 `StartIdentify` to flash physical keypad/dimmer wall LEDs, breathe individual loads gently, or step through every button on a keypad with automatic level restoration.
- **Low-End Trim & Precision Dimming** — Record each load's minimum ignition/flicker threshold with a visual dead-zone track and 1% `–` / `+` steppers.
- **Occupancy & Motion Sensors** — Live Occupied/Unoccupied state, battery health, and direct editing/testing of Occupied and Unoccupied RA3 presets.
- **Smart Audit, Gemini Copilot & Photo Setup Wizard (Optional)** — Instant local configuration audit plus optional Gemini-powered natural-language lighting Copilot (`⌘K`) and a Photo Setup Wizard that matches photos of your wallboxes to RA3 devices for rapid floor-plan placement.

## Requirements

- macOS 14 (Sonoma) or macOS 15 (Sequoia)+
- Xcode / Swift 6 toolchain
- A Lutron RadioRA 3 processor on your local network with paired LEAP TLS certificates (`<processor-ip>-bridge.crt` and `<processor-ip>.p12`)

## Build & Run

```bash
./scripts/bundle_app.sh
open ./Dimwit.app
```

## Local Setup & Privacy

All personal configuration, processor IPs, certificates, room photos, custom floor plans, and optional API keys live **exclusively** in your local macOS Application Support folder — never inside this repository:

```
~/Library/Application Support/Dimwit/
├── certs/
│   ├── <processor-ip>-bridge.crt   # Lutron RA3 processor CA certificate
│   └── <processor-ip>.p12          # Paired LEAP client PKCS#12 identity (passphrase "dimwit" or empty)
├── floorplan.json      # Optional custom floor plan (otherwise uses bundled sample_floorplan.json)
├── user_store.json     # Saved links, trims, finishes, pins, and processor IP
├── system_cache.json   # Local RA3 topology cache for instant startup
├── media/              # Optional user-attached wallbox & fixture photos
└── gemini_api_key.txt  # Optional Gemini API key for Copilot & Photo Setup Wizard
```

### Pairing Certificates

You can pair your RadioRA 3 processor over LEAP using standard open-source Lutron pairing tools (such as `pylutron-caseta`'s `lap-pair`) to obtain `<processor-ip>-bridge.crt`, `<processor-ip>.crt`, and `<processor-ip>.key`, then bundle the client key & cert into a PKCS#12 file:

```bash
openssl pkcs12 -export \
  -inkey <processor-ip>.key \
  -in <processor-ip>.crt \
  -out "$HOME/Library/Application Support/Dimwit/certs/<processor-ip>.p12" \
  -passout pass:dimwit
```

Copy `<processor-ip>-bridge.crt` into the same `certs/` directory, open **Dimwit**, enter your processor's LAN IP in the connection settings, and click **Connect**.

### Custom Floor Plan

Import any floor plan matching the schema in [`Sources/Dimwit/Resources/sample_floorplan.json`](Sources/Dimwit/Resources/sample_floorplan.json) via **File → Import Floor Plan JSON…** (`⇧⌘O`). Dimwit copies it locally to `~/Library/Application Support/Dimwit/floorplan.json`.

## License

MIT — see [`LICENSE`](LICENSE).
