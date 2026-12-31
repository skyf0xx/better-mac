<img src="docs/icon.png" width="96" alt="">

# Better Mac

An enhanced Dock, Explorer and window controls for your Mac.

Free and open source. A Windows-style taskbar, window snapping, a window switcher, file cut and paste and a file manager, in one app.

**[Download](https://github.com/skyf0xx/better-mac/releases/latest/download/Better-Mac.dmg)** · [Website](https://skyf0xx.github.io/better-mac/) · Needs macOS 27 and Apple Silicon

<table>
<tr>
<td width="50%" align="center"><img src="docs/readme/dock.gif" alt="Window previews above a Mac taskbar"><br>Window previews on the taskbar</td>
<td width="50%" align="center"><img src="docs/readme/snap.gif" alt="A window snapping to the left half of the screen"><br>Window snapping</td>
</tr>
<tr>
<td width="50%" align="center"><img src="docs/readme/tab.gif" alt="A window switcher showing every window"><br>Switch between windows, not just apps</td>
<td width="50%" align="center"><img src="docs/readme/cut.gif" alt="A file being cut from one folder and pasted into another"><br>Cut and paste files</td>
</tr>
<tr>
<td width="50%" align="center"><img src="docs/readme/green.gif" alt="The green button maximising a window"><br>The green button maximises</td>
<td width="50%" align="center"><img src="docs/readme/red.gif" alt="The red button closing a window and quitting its app"><br>The red button quits</td>
</tr>
</table>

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
- An enhanced Mac Explorer to manage your files, a Finder alternative with tabs, split view and a navigation pane
- Adjustable text size

**Dock**
- An enhanced Mac Dock to manage your apps, with a taskbar across the bottom of the screen
- Hover over an app to preview its windows, and rest on a preview to see the window at full size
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

```bash
scripts/test.sh core     # run the tests
scripts/package.sh       # build the disk image into build/
```

## Licence

[MIT](LICENSE)
