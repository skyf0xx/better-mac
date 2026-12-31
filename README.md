<img src="docs/icon.png" width="96" alt="">

# Better Mac

An enhanced Dock, Explorer and window controls for your Mac.

**[Download](https://github.com/skyf0xx/better-mac/releases/latest/download/Better-Mac.dmg)** · [Website](https://skyf0xx.github.io/better-mac/) · Needs macOS 27 and Apple Silicon

## Features

**Windows**
- The green button maximises a window instead of going full screen
- The red button quits an app when you close its last window
- Drag a window to an edge or corner to snap it into place
- <kbd>⌘</kbd> <kbd>Tab</kbd> for improved window switching

**Shortcuts**
- Double tap the title bar or menu bar to maximise a window
- <kbd>⌘</kbd> <kbd>X</kbd> then <kbd>⌘</kbd> <kbd>V</kbd> to cut and paste a file

**Files**
- An enhanced Mac Explorer to manage your files

**Dock**
- An enhanced Mac Dock to manage your apps
- Click an app’s icon to minimise its window, and again to bring it back

For settings, right-click an empty part of the taskbar.

## If macOS blocks it

macOS shows a warning the first time, because Better Mac is not registered with Apple.

1. Open Better Mac. When macOS says it was not opened, click **Done**.
2. Open **System Settings**, then **Privacy & Security**.
3. Scroll down to the message about Better Mac and click **Open Anyway**.
4. Confirm with your password or Touch ID, then click **Install**.

You only need to do this once.

## Build it yourself

You need the current Xcode and an Apple Development certificate, which is free with an Apple Account.

```bash
scripts/test.sh core     # run the tests
scripts/package.sh       # build the disk image into build/
```

## Licence

[MIT](LICENSE)
