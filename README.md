<p align="center"><img src="docs/icon.png" width="128" alt="Lookaway icon"></p>

# Lookaway

**Your Mac's screen blurs when you look away — powered by your AirPods' motion sensors or your Mac's camera.**

Lookaway is a tiny open-source macOS menu bar app. It follows your attention — head tracking from compatible AirPods, and/or face analysis from the camera — and as soon as you turn away from the screen, leave your desk, or someone else looks over your shoulder, it blurs every display. Look back and everything clears.

Useful in open spaces, cafés, trains — or just to play with head tracking on macOS.

<p align="center">
  <a href="https://maeldd.github.io/lookaway/"><b>🌐 Website &amp; live demo</b></a> ·
  <a href="https://github.com/maeldd/lookaway/releases/latest"><b>⬇️ Download</b></a> ·
  <a href="README.fr.md">🇫🇷 Version française</a>
</p>

---

## Features

- 🎧 **Head tracking via AirPods** — uses `CMHeadphoneMotionManager` (the same sensors as Apple's dynamic head tracking).
- 📷 **Attention via the camera** — face orientation, presence, a second face looking at your screen, and optionally your eyes (Vision framework, on-device).
- 🌫️ **Two blur modes** — a directional veil that sweeps in the direction your head turns, or a full-screen blur that fades in at once.
- 🎯 **Comfort zone** — small movements while reading are ignored (2–30°, default 15°).
- 📏 **Progressive cover** — full cover is reached a configurable angle beyond the comfort zone (default +18°).
- ⏱️ **Timing** — delay before blurring (ignore quick glances), fade-in and fade-out durations.
- ⌨️ **Global shortcuts** — recenter with ⌃⌥⌘L (customizable); **Esc** always clears an active veil.
- 🖥️ **Multi-display** — every screen is covered.
- 🔒 **Private by design** — no network, no analytics, no screen recording permission. The blur is rendered by macOS itself (`NSVisualEffectView`), so the app never sees your screen content. Camera frames are analyzed in memory and never stored or sent. Only *Motion* (AirPods) and/or *Camera* access is requested.

## Requirements

| | |
|---|---|
| macOS | 14 Sonoma or later |
| AirPods *(AirPods source)* | AirPods (3rd gen or later), AirPods Pro (all), AirPods Max (all) |
| Camera *(Camera source)* | Built-in or external webcam, or Continuity Camera |
| Build | Xcode 15+ or the Swift 5.9+ command line tools |

AirPods 1st and 2nd gen have no head-tracking sensors and are not supported. Keep your AirPods connected **to the Mac** while using the app. No compatible AirPods? Use the **Camera** source.

## Download

Grab the latest **`Lookaway-x.y.z.zip`** from the [Releases page](https://github.com/maeldd/lookaway/releases/latest), unzip it and move **Lookaway.app** to `/Applications`.

The app is not notarized by Apple, so the first time right-click it → **Open** → **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Lookaway.app
```

## Install (build from source)

```bash
git clone https://github.com/maeldd/lookaway.git
cd lookaway
./build.sh
open build/Lookaway.app
```

`build.sh` compiles a universal binary (Apple Silicon + Intel), assembles `build/Lookaway.app` and signs it ad hoc. To keep it, drag `build/Lookaway.app` into `/Applications`.

On first launch macOS asks for access to **Motion & Fitness** — accept it, otherwise the app cannot read your head movements.

> Development builds of every push to `main` are also available as artifacts in the *Actions* tab.

## Usage

1. Put on your AirPods and look at your screen.
2. Click the 👁 icon in the menu bar → **Recenter** (or press ⌃⌥⌘L). The app also calibrates automatically on the first reading.
3. Turn your head: past the comfort zone, the veil sweeps in. Look back and it clears.
4. Press **Esc** to dismiss the veil until you look back at the screen.

### Camera source

In **Settings → Source**, choose **Camera** or **AirPods + Camera** (the first one to detect lost attention wins). macOS asks for camera access the first time. Then:

| Option | Default | What it does |
|---|---|---|
| Blur when nobody is in front of the screen | On | You stand up → full blur at once |
| Blur when someone else is looking | On | A second face close enough to read the screen → full blur |
| Use eye tracking (experimental) | Off | Eyes closed for more than 0.6 s → full blur; lateral gaze adds to the head angle |

Head angles from the camera use the same comfort zone, blur type and timing as the AirPods. If your camera is not in front of you (external monitor), look at the screen and **Recenter**. The camera's green light stays on while it is used; it turns off when you switch back to AirPods or disable protection.

Menu bar icon:

| Icon | Meaning |
|---|---|
| `eye` | Protection active, AirPods connected |
| `eye` with ⚠️ | Protection active, waiting for compatible AirPods |
| `eye.slash` | Protection disabled |

### Settings

Open **Settings…** from the menu bar (⌘,). The interface is in English, and in French when your Mac is set to French.

| Setting | Range | Default | What it does |
|---|---|---|---|
| Detect attention with | AirPods / Camera / both | AirPods | Source(s) of attention, see [Camera source](#camera-source) |
| Comfort zone | 2–30° | 15° | Head movement ignored below this angle |
| Blur type | — | Sweeping veil | *Sweeping veil*: a directional veil covers the screen progressively with the angle. *Full blur*: the whole screen blurs at once (simple fade) as soon as you leave the comfort zone |
| Full cover at | +5–45° | +18° | *(Sweeping veil only)* Extra angle beyond the comfort zone at which the screen is fully covered |
| Intensity | 30–100% | 100% | Strength of the blur |
| Sweep direction | — | With the head | *(Sweeping veil only)* *With the head*: head turned left → blur starts on the right edge and moves left. *From the side you look at*: the opposite |
| Delay before blur | 0–3 s | 0 s | Time spent outside the comfort zone before the blur starts |
| Fade-in duration | 0–2 s | 0.3 s | Time for the veil to fully cover the screen |
| Fade-out duration | 0–2 s | 0.15 s | Time for the screen to clear when you look back |
| Recenter shortcut | — | ⌃⌥⌘L | Click and type a new shortcut (needs at least one modifier) |
| Launch at login | — | Off | Starts Lookaway when you log in |

**Preview without AirPods:** click *Preview* in Settings, or run

```bash
open --env LOOKAWAY_DEMO=1 build/Lookaway.app
```

## How it works

```
AirPods ──► CMHeadphoneMotionManager ──► HeadTracker ───┐
            (attitude quaternion)        yaw/pitch vs   │
                                         calibrated     ├──► AppDelegate ──► ShieldController
                                         center         │    combine sources, one borderless window
Camera ───► AVCaptureSession ──────────► CameraTracker ─┘    comfort zone,    per screen, blur +
            (8 frames/s analyzed)        Vision: faces,      delay, Esc       tint, gradient mask
                                         yaw/pitch, eyes                      animated at 60 fps
```

1. **`HeadTracker`** receives the head attitude, expresses it relative to the calibrated center (`multiply(byInverseOf:)`), converts it to yaw/pitch in degrees and smooths it.
   **`CameraTracker`** runs `VNDetectFaceRectanglesRequest` (revision 3, which gives yaw/pitch) on ~8 frames per second, ignores faces too far to read the screen, and optionally uses `VNDetectFaceLandmarksRequest` to estimate eye openness and lateral gaze from the pupils.
2. **`AppDelegate`** keeps the larger deviation of the active sources, treats "nobody", "second face" and "eyes closed" as a full loss of attention, applies the comfort zone, delay and Esc dismissal, and computes a target cover `0…1`.
3. **`ShieldController`** animates toward that target (rate-limited by the fade durations) and updates a gradient mask on a full-screen, click-through `NSVisualEffectView` window at `.screenSaver` level.
4. **`HotKey`** registers global shortcuts through Carbon's `RegisterEventHotKey`, which needs no Accessibility permission. Esc is only captured while the veil is visible.

### Project layout

| File | Role |
|---|---|
| [`Sources/Lookaway/HeadTracker.swift`](Sources/Lookaway/HeadTracker.swift) | AirPods motion, calibration, smoothing |
| [`Sources/Lookaway/CameraTracker.swift`](Sources/Lookaway/CameraTracker.swift) | Camera capture, Vision face/eye analysis |
| [`Sources/Lookaway/ShieldController.swift`](Sources/Lookaway/ShieldController.swift) | Overlay windows, directional mask, animation, preview |
| [`Sources/Lookaway/AppDelegate.swift`](Sources/Lookaway/AppDelegate.swift) | Menu bar, comfort zone / delay / Esc / recenter logic |
| [`Sources/Lookaway/SettingsView.swift`](Sources/Lookaway/SettingsView.swift) | SwiftUI settings, shortcut recorder, launch at login |
| [`Sources/Lookaway/Settings.swift`](Sources/Lookaway/Settings.swift) | Persisted preferences (`UserDefaults`) |
| [`Sources/Lookaway/HotKey.swift`](Sources/Lookaway/HotKey.swift) | Global shortcuts (Carbon) |
| [`Resources/Info.plist`](Resources/Info.plist) | Bundle info, `LSUIElement`, motion and camera usage descriptions |
| [`Resources/Lookaway.entitlements`](Resources/Lookaway.entitlements) | Camera entitlement required by the hardened runtime |
| [`Resources/fr.lproj/`](Resources/fr.lproj) | French translation (keys are the English strings, see `Localization.swift`) |
| [`build.sh`](build.sh) | Build + bundle + ad hoc signing |
| [`scripts/make-icon.sh`](scripts/make-icon.sh) | Regenerates `Resources/AppIcon.icns` from the drawing code in `scripts/make-icon.swift` |

## Troubleshooting

- **"Waiting for compatible AirPods…"** — make sure the AirPods are connected to *this* Mac (not just to your iPhone) and are a supported model. Try playing a sound to wake them.
- **"Motion access denied"** — System Settings → Privacy & Security → Motion & Fitness → enable Lookaway.
- **The veil starts while I'm looking at the screen** — Recenter (⌃⌥⌘L) while looking straight at the screen, or widen the comfort zone.
- **The veil flickers on quick glances** — add a *Delay before blur* of 0.3–0.6 s.
- **Launch at login fails** — move the app to `/Applications` first.
- **"Camera access denied"** — System Settings → Privacy & Security → Camera → enable Lookaway.
- **Camera: the blur sweeps from the wrong side** — set `yawSign` to `-1` in `CameraTracker.swift` and open an issue with your camera model.
- **Camera: false "second face"** (photo or poster behind you) — turn off *Blur when someone else is looking*, or move the frame out of view.
- **Reset all settings** — `defaults delete app.lookaway.Lookaway`.

## Ideas to play with

- Per-direction thresholds (e.g. tolerate looking down at a keyboard).
- Different effects: pixelation, full black, a custom image.
- Auto-lock the screen after N seconds away.
- Pause automatically during video calls or fullscreen video.
- Show a small camera preview in Settings to help positioning.
- More languages: add a `Resources/<lang>.lproj/Localizable.strings` (see the French one).
- Notarized release builds, a Homebrew cask.

Pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
