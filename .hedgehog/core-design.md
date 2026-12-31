# Core design: mac-desktop

**System shape:** a native macOS desktop app that adds Windows-style behaviour to the whole system.

## Stack

Swift 6, SwiftPM, AppKit with SwiftUI for simple views, Swift Testing. This substitutes for the Electron default because deep macOS integration is a hard requirement: Accessibility, event taps, ScreenCaptureKit and private window-server calls. No third-party packages at the start; one may be added where it clearly saves work.

- **Composition:** explicit initialiser injection. Core defines protocols; System implements them; Features wires them together.
- **Error model:** typed Swift errors, one enum per module.
- **Config:** small Codable settings stored by Runtime in Application Support. No secrets.
- **Entrypoints:** `Sources/ShellApp` and `Sources/ExplorerApp`. Each loads the features whose `host` matches it.

## Layers

Based on the desktop-app blueprint. Its `ipc` layer is dropped because the stack is native. `probe` is added, and `renderer` is merged with wiring into `feature`.

| Layer | Owns | Why it sits here |
|---|---|---|
| runtime (once) | Shared event tap, permission checks, settings, the Feature protocol, app shells, start at login | Every module needs it, and two modules must not install competing event taps |
| probe | A small standalone program per module that exercises its least certain macOS behaviour | A failed assumption changes the rules built after it |
| core | Pure decisions with no macOS UI or Accessibility imports | Testable without permissions or a screen |
| system | Adapters that call macOS | Implements the protocols core defines |
| feature | Interface and wiring for one module | Makes the module usable on its own |

A probe that needs a person (a gesture, a permission) says so and records the confirmed result in its folder. A probe that disproves an approach records the fallback used.

## Module axis

Yes: eight modules, each walking probe, core, system and feature. `pattern` is `vertical-slice`. Each finished module is usable without waiting for the rest.

- **Seams:** Explorer operations use the clipboard module's cut. The switcher uses the taskbar's thumbnails. Path paste uses the path copied by operations. Each is closed in the dependent module's `feature` layer, which may import earlier modules.
- **Feature registration:** the list of features is generated from the folders in `Sources/Features` at build time and is not committed, so no module edits a shared file.
- **Reachability:** not applicable. Nothing is served through a router.
- **Deployment:** no layer deploys. `scripts/bundle.sh` builds and signs into `build/`.

## Verification

`scripts/test.sh <layer> [module]` builds everything, runs the whole suite and fails if the named module has no tests. For core it also rejects imports of AppKit, SwiftUI, ApplicationServices and ScreenCaptureKit. How gestures and dragging feel is confirmed by the user on each finished module.

## Unresolved

Whether macOS allows: Cmd+Tab takeover, three-finger tap detection, telling browser profiles apart, finding and activating windows on other Spaces, and making Explorer the default folder handler. Each has a fallback in project.md or 04-prd.md.
