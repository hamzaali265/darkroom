<div align="center">

<img src="docs/logo.png" width="96" alt="Darkroom logo" />

# Darkroom

**What if mobile interfaces felt like real physical objects?**

A tactile, cinematic photo roll you develop by hand — built in pure Flutter with custom GLSL shaders, spring physics, and zero third-party packages.

[![Flutter](https://img.shields.io/badge/Flutter-Pure%20SDK-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-%5E3.13-0175C2?style=flat-square&logo=dart&logoColor=white)](https://dart.dev)
[![Dependencies](https://img.shields.io/badge/Third--Party%20Packages-0-2ea44f?style=flat-square)](#technical-highlights)
[![Shaders](https://img.shields.io/badge/Shaders-GLSL%20Fragment-d9381e?style=flat-square)](#architecture)

<br />

<img src="docs/demo.gif" width="320" alt="Darkroom demo — from red safelight film roll to chemical tray development and scrapbook page turns" />

</div>

---

## The Concept

Instead of a standard grid gallery, **Darkroom** turns your phone into a single continuous darkroom bench.

Everything begins under a deep **red safelight**, where you can't see any color at all. The only way to bring color into the room is to develop a photograph: as the latent image emerges in the chemical tray and color soaks outward from monochrome, the room lights gradually come up with it.

There are no buttons or chrome — every cue is handwritten in marker on masking tape stuck to the bench.

## Tactile Interactions

- **Film Roll** — Flick the 35mm strip and it coasts with realistic inertia, ripples when moving fast, curls away at both edges, and settles cleanly onto a frame.
- **Developer Tray** — Drag a negative straight out of the film strip and splash it into the bath. Shadows form first, followed by full black-and-white tones, then color blooms outward. Rocking the tray agitates the liquid and speeds up development.
- **Unbroken Drag to Scrapbook** — Lift the wet print out of the tray and keep holding: the bench slides away beneath your finger and the scrapbook opens directly under the print. Drop it onto the page and masking tape plus a pencilled caption follow.
- **Bowing Page Turns** — Grab a corner to peel and bend pages with realistic curl, reverse-side shading, and spring-settled turns. Pull down at any time to return to the film bench.

## Technical Highlights

- **Zero third-party packages** — Built solely on the Flutter SDK (`uses-material-design: false`, no external runtime dependencies).
- **Custom GLSL fragment shaders** — `shaders/develop.frag` simulates liquid ripples, refraction, caustics, and chemical development stages; `shaders/bench.frag` renders the bench surface and ambient darkroom lighting.
- **Custom physics & paper mesh** — Event-timestamped velocity tracking, damped springs, film strip inertia, and a deforming sheet mesh (`lib/sheet_mesh.dart`) so held prints trail from your finger and pages bow as they turn.
- **Headless-testable state** — `lib/darkroom.dart` owns every object, gesture rule, and transition with zero rendering coupling, allowing the unit test suite (`test/darkroom_test.dart`) to drive the full flow directly.
- **Frame-exact 60 fps exporter** — Includes a scripted touch driver (`lib/demo.dart`) and deterministic video renderer (`tool/record.sh`) that feeds real pointer events through the live gesture code.

## Getting Started

### Prerequisites

- Flutter SDK (Dart `^3.13.0`)
- An iOS Simulator, Android Emulator, or physical device
- `ffmpeg` *(optional — only needed to export 60 fps video recordings)*

### Run the App

```bash
flutter pub get
flutter run
```

### Run the Scripted 20-Second Demo

```bash
flutter run --dart-define=DEMO=true
```

### Run Tests

```bash
flutter test
```

### Render a 60 fps Recording

With an iOS Simulator booted and `ffmpeg` installed:

```bash
tool/record.sh out.mp4
```

## Architecture

| File | Responsibility |
|---|---|
| [`lib/darkroom.dart`](lib/darkroom.dart) | Core state machine for every object and gesture rule, decoupled from rendering for direct testing. |
| [`lib/physics.dart`](lib/physics.dart) | Damped springs, film strip inertia, and event-timestamped finger velocity tracking. |
| [`shaders/develop.frag`](shaders/develop.frag) | Chemical bath shader: ripples, refraction, caustics, and monochrome-to-color print chemistry. |
| [`shaders/bench.frag`](shaders/bench.frag) | Darkroom bench texture and safelight-to-daylight illumination. |
| [`lib/sheet_mesh.dart`](lib/sheet_mesh.dart) | Deforming paper mesh for trailing wet prints and peeling, bowing scrapbook pages. |
| [`lib/scene_painter.dart`](lib/scene_painter.dart) | Renders the bench, tray, film roll, scrapbook, and dynamic room lighting. |
| [`lib/prints.dart`](lib/prints.dart) | Bakes film frames, prints, and scrapbook pages into GPU textures. |
| [`lib/roll.dart`](lib/roll.dart) | Defines the 12-frame photo roll — edit this to load your own photographs. |
| [`lib/demo.dart`](lib/demo.dart) & [`lib/export.dart`](lib/export.dart) | Scripted pointer driver and frame-exact video exporter. |
| [`test/darkroom_test.dart`](test/darkroom_test.dart) | Unit tests covering film inertia, tray development, drag-to-scrapbook, and page turns. |

> **Note:** The scrapbook is stored in memory only and resets fresh on each app launch.

## Credits & References

- **Motion References** — Inspired by [Droplay's album drag interaction](https://github.com/21ar/open-ui/blob/main/guides/shots/0732/DESIGN.md) and the Paper Mono page flip, both catalogued in Open UI.
- **Photography** — 12 photographs from Unsplash via Lorem Picsum: Schicka (`306`), Anton Sulsky (`124`), Afroz Nawaf (`322`), Dietmar Becker (`133`), POR7O (`419`), Charles L. (`308`), Austin Ban (`401`), Linh Nguyen (`164`), Alexander Shustov (`76`), Loudge (`402`), Chris Brignola (`392`), Cas Cornelissen (`360`).
- **Typography** — Covered By Your Grace, Reenie Beanie, and Saira Extra Condensed (all SIL OFL).

---

<div align="center">

Built by **Hamza Ali** · [Portfolio](https://hamza-ali-portfolio-xi.vercel.app/) · [GitHub](https://github.com/hamzaali265) · [LinkedIn](https://www.linkedin.com/in/hamzadev265/)

</div>
