<div align="center">

<img src="docs/app-icon.png" alt="Dimwit App Icon" width="108" height="108" />

# Dimwit

**A fast, native macOS studio for inspecting, controlling, and programming Lutron RadioRA 3 lighting systems directly over local LEAP — no Windows VM, no cloud.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B%20Sonoma%20%2F%20Sequoia-0F172A?style=flat-square&logo=apple&logoColor=white)](https://github.com/pwolpe/dimwit)
[![SwiftUI](https://img.shields.io/badge/Built%20with-SwiftUI%20%26%20Network.framework-F05138?style=flat-square&logo=swift&logoColor=white)](https://github.com/pwolpe/dimwit)
[![Lutron RadioRA 3](https://img.shields.io/badge/Lutron-RadioRA%203%20%C2%B7%20Local%20LEAP-F59E0B?style=flat-square)](https://github.com/pwolpe/dimwit)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)](LICENSE)

[Why Dimwit?](#why-dimwit) · [Feature Tour](#feature-tour) · [Hardware Support](#supported-hardware) · [Quick Start](#quick-start) · [Privacy & Local Storage](#privacy--local-storage)

<br />

<img src="docs/screenshots/hero-floorplan.png" alt="Dimwit Living Floor Plan showing Cedar Ridge Residence with live room glow, occupancy sensors, and Real-Time Live Activity feed" width="100%" />

<sub><em>Shown above: the fictional <strong>Cedar Ridge Residence</strong> demo home — real-time room glow, live occupancy monitoring, and instant activity feed over local LEAP TLS.</em></sub>

</div>

---

## Why Dimwit?

If you live with **Lutron RadioRA 3**, you love how rock-solid the hardware is — and you probably hate booting a Windows VM and Lutron Designer just to nudge a chandelier fade time, keep two bedside keypads identical, figure out which LED strip flickers below 11%, or verify what a `Goodnight` button actually touches.

**Dimwit fixes that** with a native Apple Silicon SwiftUI app that talks directly to your RadioRA 3 processor over local mTLS LEAP (port `8081`):

- **Zero Windows VM, Zero Cloud** — Connects directly on your LAN using Apple's `Network.framework` with in-memory mTLS (`kSecImportToMemoryOnly` on macOS 15+, zero Keychain prompts) and auto-reconnects when your Mac wakes from sleep.
- **Native Hardware Programming** — Edits write straight back to your RadioRA 3 processor's presets and engravings. Close your MacBook and every keypad, dimmer, and scene keeps running natively on your processor at hardware speed.
- **Instant `<5ms` Startup** — Caches your RA3 topology locally for frame-1 responsiveness while live `/zone/status`, `/area/status`, and button-press subscriptions stream in the background.

---

## Feature Tour

### 1. Living Architectural Floor Plan & Hover X-Ray
Import any architectural floor plan JSON (`File → Import Floor Plan JSON…`) and watch your home come alive:
- **Live Brightness Glow** — Rooms softly illuminate in proportion to real-time dimmer levels (excluding utility loads like exhaust fans so room counts stay accurate).
- **Multi-Fixture Circuits & Magnetic Blueprint Snapping** — Place multiple physical downlights, monopoints, directional sconces, pendants, and linear LED cove strips onto a single RA3 load circuit with live alignment guides.
- **Room Focus Zoom & Hover X-Ray** — Click any room to smoothly zoom in; hover over any keypad, dimmer, or fixture to reveal electric-green hardwired circuit paths (`⚡`), wireless scene links, and linked twin bridges.
- **Living Home Pulse, Quick Scenes & Live Activity Feed** — Run whole-home Scenes (mapped or unmapped, like `Cleaning` or `Party`) in one click from the Home screen with live match halos, while watching physical wall presses, dimmer adjustments, and Radio Powr Savr occupancy sensor state changes stream in real time.

---

### 2. Room Presets, Composable Scenes & Unified Links (`∞`)

Go beyond RadioRA 3's flat per-button presets — define reusable room-level presets and snap them together into keypad buttons or virtual whole-home scenes while Dimwit compiles and syncs every flat preset down to your RA3 processor:

- **Room Presets (Live Halos & Auto-Discovery)** — Save named full or partial presets directly on any room (e.g., `Bright`, `Medium`, `Low`, `Nightlight`, `Off`) — sorted automatically brightest → darkest, playable live over LEAP with smooth 2s fades, glowing when real-time dimmers match, and showing an instant clickable **`Used by`** ribbon of every Scene and keypad button calling them. Dimwit can also scan your existing keypads to auto-discover and link duplicate room settings in one click.
- **Composable & Unmapped Scenes (`Scenes`)** — Build whole-home scenes from reusable Room Presets + loose lights — including **unmapped virtual scenes** (like one-click `Cleaning Mode` at 100% indoor lights or `Party`) playable straight from Dimwit without needing a physical wall button, plus per-button inheritance overrides when mapped across multiple keypads.
- **Linked Keypads (`∞`)** — Mirror twin keypads (like left & right bedside keypads or dual entryway stations) so every level, fade time, and engraving stays in lockstep.
- **Linked Lights (`∞`)** — Pair split dimmers/circuits (such as North & South kitchen island pendants) so they appear and dim as one combined fixture everywhere, with automatic mismatch auditing across all keypad buttons.
- **Authentic Multi-Gang Wallplates** — Proportionate `2.94" × 4.69"` Claro wallplates for Sunnata, seeTouch (3B / 6B), Pico (2B / 3BRL / 4B including diagonal `PJ2-3BRL-GWG` White/Gray), and Maestro dimmers/switches — complete with per-slot finish colors (`White`, `White / Gray`, `Light Almond`, `Gray`, `Black`) and passive slots for wired 3-way Maestro companions and blank plates.
- **External Drift Resolution** — If a button or twin keypad is edited outside Dimwit (in Lutron Designer or the Lutron app), Dimwit flags it and lets you pick which version to keep in one click.

<p align="center">
  <img src="docs/screenshots/keypad-multigang-scene.png" alt="3-Gang Kitchen Sunnata and Maestro wallbox with linked Dinner button and floor plan scene blast radius" width="100%" />
</p>
<p align="center">
  <sub><em>3-gang Sunnata + Maestro wallbox inspector showing a shared <code>∞ Dinner</code> linked button and live floor plan blast radius.</em></sub>
</p>

<p align="center">
  <img src="docs/screenshots/linked-twins-goodnight.png" alt="Primary Bedside Linked Twin seeTouch 6-button keypads inheriting Night scene with per-button overrides" width="100%" />
</p>
<p align="center">
  <sub><em><code>∞ Primary Bedside Twins</code> (seeTouch 6-button) inheriting the shared <code>Night</code> scene with <code>+2</code> bedroom-only overrides.</em></sub>
</p>

---

### 3. Room-First Blast Radius Explorer & Printable Cheat Sheets

Stop tracing spiderwebs across 40 zones just to understand one button. Switch to **Connections** to inspect any keypad, button, or shared scene with room-level clarity:
- **Spatial Blast Radius Heat Map** — Instant mini floor-plan overview showing which rooms turn on, which turn off, and which stay completely untouched.
- **Expandable Affected Room Cards** — Drill into individual rooms, adjust brightness/fade times, or **Capture Current Live Levels** straight from your home into the scene.
- **Printable Lighting Cheat Sheet** — Export a clean US Letter HTML/PDF guest guide summarizing every keypad, Linked Twin group, and automatic motion sensor.

<p align="center">
  <img src="docs/screenshots/connections-blast-radius.png" alt="Room-First Blast Radius Explorer showing spatial floor plan heat map and affected room cards" width="100%" />
</p>

---

### 4. Low-End Trim, Hardwired Traces & Cold-Start LED Calibration

Modern LED tape and architectural drivers often stay lit down to 4% when dimmed *down*, yet fail to ignite from `Off` below 11%.
- **Visual Dead-Zone Dimmer Track** — Record each load's Low-End Trim with `–` / `+` 1% steppers and an instant `Min %` quick jump.
- **Cold-Start Minimum Finder (`+ Find Min…`)** — Runs an automated **Off → On binary search** against your real RA3 dimmer (discharging the LED driver between steps and using a realistic `2s` fade matching real keypad scenes) to pinpoint the exact cold-start ignition threshold.
- **Physical Hardware Locate** — Trigger native RA3 `StartIdentify` to flash physical wallplate LEDs, pulse individual loads, or step through every light on a keypad button with automatic level restoration.

<p align="center">
  <img src="docs/screenshots/light-inspector-trim.png" alt="Light Inspector showing 11% Low-End Trim dead-zone slider, hardwired dimmer wire, and controlling buttons" width="100%" />
</p>

---

### 5. Lutron-Compliant Engraving Designer & Dealer Order Export

Design button engravings without guessing Lutron's dealer constraints:
- Enforces official per-family character limits, line counts, allowed laser-engraved symbols, alignment rules, and Lutron's icon catalog across **Sunnata**, **seeTouch**, and **Pico**.
- Export a dealer-ready **Printable Spec Sheet (HTML / PDF)** (`⇧⌘E`) or **Spreadsheet (CSV)** grouped by room, model family, finish color, and Linked Twin status.

<p align="center">
  <img src="docs/screenshots/engraving-designer.png" alt="Lutron-compliant Engraving Designer with live button preview, character limit validation, and icon picker" width="100%" />
</p>

---

### 6. Instant Smart Audit, Optional Gemini Copilot (`⌘K`) & Photo Setup Wizard

- **Zero-Key Smart Audit** — Runs locally in `<5ms` to catch real RadioRA 3 programming bugs:
  - Presets dimming a load below its calibrated Low-End Trim (flicker / cold-start dropout risk)
  - `Away`, `Goodnight`, or `All Off` buttons missing lights (automatically skipping exhaust fans and occupancy-sensor rooms)
  - Linked Light pairs set to mismatched levels on a keypad button
  - Engravings exceeding Lutron's character limits
  - One-click fixes and per-finding dismissal so your audit stays noise-free
- **Optional Gemini Copilot (`⌘K`)** — Bring your own Gemini API key to ask natural-language questions about your lighting or propose whole-home scene adjustments.
- **Photo Setup Wizard** — Drop in a folder of wallbox photos and quickly match them to your RA3 devices for rapid floor-plan placement.

<p align="center">
  <img src="docs/screenshots/smart-audit.png" alt="Dimwit Assistant Smart Audit catching below-trim presets, forgotten Away lights, and over-limit engravings" width="100%" />
</p>

---

## Supported Hardware

| Category | Supported Lutron RadioRA 3 Hardware |
| :--- | :--- |
| **Processor** | RadioRA 3 Processor over Local LEAP TLS (port `8081`) |
| **Keypads** | Sunnata RF Keypads (`RRST-W3RL`, etc.), seeTouch 3-Button & 6-Button Keypads (`RRD-W3BSRL`, `RRD-W6BRL`), Hybrid Keypads |
| **Remotes** | Pico 2-Button, 3-Button + Raise/Lower (including `PJ2-3BRL-GWG` White/Gray), and 4-Button Scene Remotes |
| **Load Controls** | Sunnata & Maestro RF Dimmers, Switches, Multi-Gang Wallboxes, Concealed Load Banks |
| **Passive Slots** | Wired 3-Way Maestro Companions (`RD-RD`) and Blank Claro Filler Plates inside multi-gang wallboxes |
| **Sensors** | Radio Powr Savr Occupancy / Vacancy Sensors (`LRF2-OCR2B-P`) — live Occupied/Unoccupied state, battery health, and direct Occupied/Unoccupied preset editing |
| **Finishes** | White, White / Gray, Light Almond, Gray, Black (configurable per device or per multi-gang slot) |

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘F` | Universal instant search across rooms, lights, keypads, hardware types, and links |
| `⌘K` | Open **Dimwit Assistant** (Smart Audit & optional Gemini Copilot) |
| `⌘R` | Sync live topology & state with RadioRA 3 processor |
| `⇧⌘E` | Export Printable Lutron Engraving Order Sheet (HTML / PDF) |
| `Esc` | Stop Hardware Locate, exit Room Focus zoom, or clear selection |

---

## Quick Start

### Requirements

- **macOS 14 (Sonoma)** or **macOS 15 (Sequoia)+**
- **Xcode / Swift 5.10+** toolchain
- A **Lutron RadioRA 3** processor on your local network

### 1. Build the Native App

```bash
git clone https://github.com/pwolpe/dimwit.git
cd dimwit
./scripts/bundle_app.sh
open ./Dimwit.app
```

### 2. Pair LEAP TLS Certificates

Pair your RadioRA 3 processor once using an open-source LEAP pairing tool (such as [`pylutron-caseta`](https://github.com/gurumitts/pylutron-caseta)'s `lap-pair`) to generate `<processor-ip>-bridge.crt`, `<processor-ip>.crt`, and `<processor-ip>.key`.

Bundle your client key & certificate into PKCS#12 and place both files in `~/Library/Application Support/Dimwit/certs/`:

```bash
PROCESSOR_IP="192.168.1.40"   # Replace with your RA3 processor LAN IP
CERTS_DIR="$HOME/Library/Application Support/Dimwit/certs"
mkdir -p "$CERTS_DIR"

# Export client PKCS#12 identity (Dimwit accepts passphrase "dimwit" or empty)
openssl pkcs12 -export \
  -inkey "${PROCESSOR_IP}.key" \
  -in "${PROCESSOR_IP}.crt" \
  -out "${CERTS_DIR}/${PROCESSOR_IP}.p12" \
  -passout pass:dimwit

# Copy processor CA certificate alongside the .p12
cp "${PROCESSOR_IP}-bridge.crt" "${CERTS_DIR}/"
```

### 3. Configure Processor IP & Sync

Set your processor's LAN IP in `~/Library/Application Support/Dimwit/user_store.json` (if you don't have one yet):

```bash
cat << 'EOF' > "$HOME/Library/Application Support/Dimwit/user_store.json"
{
  "host": "192.168.1.40"
}
EOF
```

Launch **Dimwit.app** and press **`⌘R`** (or click **Sync**) to pull your live RadioRA 3 areas, zones, keypads, sensors, and presets.

### 4. Import Your Own Floor Plan (Optional)

Dimwit ships with the **Cedar Ridge Residence** sample floor plan ([`Sources/Dimwit/Resources/sample_floorplan.json`](Sources/Dimwit/Resources/sample_floorplan.json)). To load your own home, create a JSON file matching the same schema and choose **File → Import Floor Plan JSON…** — Dimwit copies it privately to `~/Library/Application Support/Dimwit/floorplan.json`.

---

## Privacy & Local Storage

All personal configuration, processor IPs, TLS certificates, floor plans, wallbox photos, and optional API keys live **exclusively** inside your local macOS Application Support directory — never in this repository and never sent to third-party servers (unless you explicitly opt into Gemini Copilot with your own API key):

```text
~/Library/Application Support/Dimwit/
├── certs/
│   ├── <processor-ip>-bridge.crt   # Lutron RA3 processor CA certificate
│   └── <processor-ip>.p12          # Paired LEAP client PKCS#12 identity
├── floorplan.json                  # Optional private floor plan JSON
├── user_store.json                 # Processor IP, Links (∞), Low-End Trims, finishes, pins
├── system_cache.json               # Local RA3 topology cache for instant <5ms cold start
├── media/                          # Optional local wallbox & fixture photos
└── gemini_api_key.txt              # Optional Gemini API key for Copilot & Photo Setup
```

---

## License & Disclaimer

Released under the **MIT License** — see [`LICENSE`](LICENSE).

<sub>Dimwit is an independent, community-built open-source project and is not affiliated with, endorsed by, or sponsored by Lutron Electronics Co., Inc. Lutron, RadioRA 3, Sunnata, seeTouch, Pico, Maestro, Claro, and Radio Powr Savr are trademarks of Lutron Electronics Co., Inc.</sub>
