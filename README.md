<img src="docs/icon.png" width="96" alt="">

# Better Mac

An enhanced Dock, Explorer and window controls for your Mac.

**[Download](https://skyf0xx.github.io/better-mac/#install)**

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
- An enhanced Mac Explorer to manage your files
- Adjustable text size

**Dock**
- An enhanced Mac Dock to manage your apps
- Hover over an app to preview its windows
- Click an app’s icon to toggle its window

For settings, right-click an empty part of the taskbar.

## Build it yourself

```bash
scripts/test.sh core     # run the tests
scripts/package.sh       # build the disk image into build/
```

## Licence

[MIT](LICENSE)
