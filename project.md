# Windows-style desktop for macOS

## Purpose

macOS has gaps that people fill with several separate apps: Command X for cut and paste, Bloom for file management, Sidebar for the Dock, and Hammerspoon or BetterTouchTool for maximise and restore. This project replaces them with one product: a Windows-style taskbar, a file explorer, and the window and clipboard behaviour that goes with them.

## Principles

- **Public, but opinionated.** Free and open source under the MIT licence. It is made for how its owner works, and others are welcome to use it.
- **Decide for the user.** Ship one good UX and few settings. For example, taskbar icons sit on the left, with no centring option.
- **Self-contained.** No dependency on Hammerspoon, BetterTouchTool or any other utility.
- **Latest only.** macOS 27 on Apple Silicon, built with the current Xcode. No backward compatibility.
- **Common path first.** Unusual apps and setups are not a v1 concern, except where work could be lost.
- **Private.** File names, contents, window titles and screenshots never leave the Mac.

## Technical approach

| Area | Decision |
|---|---|
| Language | Swift. SwiftUI for simple views; AppKit for panels, file lists and drag-and-drop |
| Structure | One Swift package with two apps, assembled and signed by a build script |
| **Shell** app | Background app: taskbar, window management, switcher, global cut/paste, gestures |
| **Explorer** app | Normal app: the file manager. Runs without Shell or its permissions |
| Libraries | System frameworks first; a third-party package where it clearly saves work. No dependency on another app |
| Distribution | `scripts/release.sh` makes a GitHub release for every deploy. Public builds are signed with a certificate of their own, made by `scripts/release-identity.sh`, which names no person and keeps macOS permissions across updates. Local builds use the Apple Development certificate |
| macOS warning | Without a paid Apple Developer account the app cannot be notarised, so macOS blocks the first launch. The web page, the README, each release and a text file in the disk image explain "Open Anyway". The installer clears the download mark from the installed copy, so this happens once |

Permissions, each requested when a feature first needs it:

| Permission | Needed for |
|---|---|
| Accessibility | Controlling other apps' windows, intercepting clicks and shortcuts |
| Screen Recording | Window previews and thumbnails. macOS periodically asks the user to reconfirm it |
| Full Disk Access | Explorer access to protected folders, including the Recycle Bin. Given to Better Mac: macOS checks the outer app for Explorer, which is inside it |
| Automation (Finder) | Emptying the Recycle Bin |

## Features and feasibility

- ✅ **Doable**: supported APIs, well-understood approach
- 🟡 **Doable with limits**: works for most apps, or has a known gap
- 🧪 **Prototype first**: relies on a private API or an unproven technique

The private functions named below exist on macOS 27.0.1, but their behaviour is untested. Apple can change them in any update.

### 1. Taskbar

| Feature | Status | How |
|---|---|---|
| Persistent bar at the bottom of the screen | ✅ | Borderless, non-activating `NSPanel` shown on all Spaces; invisible and click-through on full-screen Spaces, because a panel ordered out there stays on one Space afterwards |
| Hide the macOS Dock while running | ✅ | On launch, save the user's Dock settings, then set auto-hide with a very long delay and the smallest size; restore them on quit. Mission Control shows the Dock regardless, so the bar sits one level above it and covers it. The Dock cannot be quit outright: macOS restarts it, and it also drives Mission Control |
| Keep app windows from sitting under the bar | 🧪 | macOS has no public way to reserve screen space, so resize windows that overlap the bar |
| Pinned apps: show, pin, unpin, launch | ✅ | `NSWorkspace`; pins stored locally |
| Rearrange and space buttons by dragging | ✅ | Handled in the bar's own view. The other buttons slide aside, without motion when Reduce Motion is on. The order of the pins and the gaps before them are saved |
| Adjustable size | ✅ | Right-click on empty taskbar space for three sizes and a slider. When the buttons do not fit the display, they shrink. Maximised and snapped windows are moved to the new height through Accessibility and keep the size they restore to |
| Recycle Bin | ✅ | The macOS Trash, at the right end. Its folder's link count says whether it is empty, which needs no permission. Finder empties it, on every drive, after macOS asks once to allow that |
| Downloads | ✅ | A button left of the Recycle Bin. It lists the five items that arrived last, leaving out unfinished ones, with a link that opens the folder in Explorer. Rows open, drag out, and have a right-click menu |
| Running apps and active indicator | ✅ | `NSWorkspace` notifications plus Accessibility focus events |
| Click to activate, minimise or restore | ✅ | Accessibility: raise the window, set `AXMinimized` |
| Apps with several windows | 🟡 | Accessibility lists windows on the current Space; those on other Spaces need private calls |
| Separate button per browser profile | 🧪 | All of a browser's profiles run as one app, and visible window titles do not name the profile. Look for it through Accessibility; launch a profile with the browser's `--profile-directory` option. Fallback: one button per browser |
| Finder button only while pinned or a Finder window is open | ✅ | Show Finder based on its pin and window count, ignoring the desktop, rather than on whether it is running |
| Hover previews | 🟡 | ScreenCaptureKit (`SCScreenshotManager`). Minimised windows show their last captured image |

### 2. Window management

| Feature | Status | How |
|---|---|---|
| Green button maximises instead of full screen | 🟡 | A `CGEventTap` intercepts the click, Accessibility identifies the button. Apps that draw their own buttons may not respond, and the system's hover menu on the button still appears |
| Yellow button minimises | ✅ | Native behaviour; restore from the taskbar |
| Red button closes the window, then quits the app | ✅ | Let the native close happen, then send a normal `terminate()` if no windows remain. Unsaved-work prompts still appear. Never force-quit. Finder and user-added exceptions keep running |
| Maximise and restore | ✅ | Save the frame, then set size and position through Accessibility. Detect "maximised" by comparing the full frame |
| Snap to halves and quarters | ✅ | Same mechanism, triggered by dragging to an edge or corner, with a preview overlay. Apps with a large minimum size may not fit a quarter |
| Double-click title bar to maximise or restore | 🟡 | Event tap plus a check of what is under the pointer. Tabs and custom title bars, as in browsers, are the weak spot |
| Double-click menu bar to maximise or restore | ✅ | Same, limited to the empty part of the menu bar |

The existing Hammerspoon script (`~/.hammerspoon/init.lua`) is the behavioural reference. It checks only a window's top-left corner, so a small or left-snapped window there counts as maximised, and it forgets saved sizes on reload. The full-frame check and stored frames address both.

### 3. Application switcher

| Feature | Status | How |
|---|---|---|
| Take over ⌘Tab | ✅ | The shared event tap consumes ⌘Tab before the system switcher sees it. No system setting changes, so ⌘Tab works normally again after a quit or a crash. While a password field is active macOS hides key presses from apps, and the system switcher opens instead |
| Overlay of individual windows, keyboard navigation, activate on release | ✅ | `NSPanel` overlay plus an event tap that detects ⌘ being released |
| Most-recently-used order | ✅ | Track Accessibility focus changes from launch |
| Thumbnails | 🟡 | Shared with the taskbar previews |
| Hidden and minimised windows | ✅ | Unhide or un-minimise on selection |
| Windows on other Spaces | 🧪 | Private window-server calls to list them; switching may be unreliable. If so, limit v1 to the current Space |
| Exclude chosen apps | ✅ | Stored list; the switcher always excludes itself |

### 4. Cut and paste, and path paste

| Feature | Status | How |
|---|---|---|
| ⌘X / ⌘V for files in Finder and on the desktop | ✅ | Finder can already move with ⌘C then ⌥⌘V. The event tap translates ⌘X and ⌘V into those, except while text is being edited. A cancelled or replaced cut moves nothing |
| ⌘X / ⌘V in Explorer, and between Explorer and Finder | ✅ | Shared pasteboard file URLs with a "cut" marker |
| Copy path in Explorer | ✅ | Pasteboard |
| Three-finger tap opens the path box in a file dialog, or selects the address bar in Explorer | 🟡 | macOS has no public global tap gesture, so this reads the trackpad through the private `MultitouchSupport` framework. A tap is exactly three fingers, down and up within 0.4 seconds, without moving, so three-finger drag is unaffected. Accessibility identifies open and save dialogs; in an Explorer window it selects the address bar as text; anywhere else it does nothing. In a dialog it sends ⇧⌘G and fills in the last path from Explorer's "Copy as path" |

### 5. File explorer

| Feature | Status | How |
|---|---|---|
| Navigation pane: Home, pinned Quick access in an order set by dragging, This Mac with its drives as a tree | ✅ | `NSOutlineView`; volumes from `FileManager` |
| Home and This Mac pages | ✅ | Home shows Quick access and recent files, which come from Spotlight and need access to the folders they are in. This Mac shows drives with their free space |
| Details and Large icons views, sorting, columns | ✅ | Each folder remembers its layout and sorting. `NSTableView` and `NSCollectionView`, which stay fast in large folders |
| Address bar, back, forward, up, refresh | ✅ | A click on a folder goes there, its arrow lists the folders inside, and the empty part takes a typed path. Each pane has its own history |
| Tabs, multiple windows, split pane | ✅ | Every pane is the same self-contained browser component |
| Open in default app, "Open with" | ✅ | `NSWorkspace` |
| Create, rename, move, copy, delete | ✅ | `copyfile` for progress and cancel, and renames that refuse to overwrite. A copy is written under a hidden name and renamed when complete. A move to another drive removes the original only after that. Deleted and replaced files go to the Trash |
| Drag-and-drop, context menus | ✅ | AppKit dragging and `NSMenu` |
| Right-click menu for apps | ✅ | Open, Pin to taskbar, Show package contents, the usual file commands and Properties. Pins are saved in a shared file, and the taskbar reloads it at once |
| Properties | ✅ | Opens Finder's Get Info window through its system service |
| Aliases | ✅ | An alias to a folder opens in Explorer, and an alias to an app gets the app's menu |
| Live updates when files change | ✅ | FSEvents |
| Search and filter | ✅ | One search box. The current folder narrows while typing, and matching names from its subfolders follow from a direct walk of the disk, which also finds what Spotlight leaves out. `*` and `?` work as wildcards |
| Previews | ✅ | Quick Look, with Space or the right-click menu |
| Preview pane | ✅ | Quick Look (`QLPreviewView`) on the right of the window, for the selected file. Files that exist only in iCloud are not downloaded for it |
| Archive browsing and extraction | ✅ | The built-in `bsdtar` lists and extracts zip, tar and 7z. Archives open like read-only folders. "Extract all" makes a new folder beside the archive and passes on the mark macOS puts on downloads. Password-protected archives are not supported |
| Undo | ✅ | Takes back moves, copies, renames, deletions, new items and extractions since Explorer started. Never overwrites; an undone copy goes to the Trash |
| Eject drives | ✅ | A button beside each external drive, disk image and network drive |
| Act as the default file manager | 🟡 | "Show in Finder" in other apps opens Explorer, through the `NSFileViewer` setting. It is turned on at install, and Settings in Explorer turns it off and restores the earlier choice. macOS 27 keeps opening plain folders in Finder and refuses another app for it. Finder still owns the desktop and the open/save dialogs |

Denied access, disconnected drives, read-only locations and failed operations show a clear error and never lose data.

### 6. App-wide

| Feature | Status | How |
|---|---|---|
| One app, one disk image | ✅ | `scripts/package.sh` builds `build/Better Mac <version>.dmg`. Explorer is inside the main app. The version comes from `Resources/Shell-Info.plist` |
| Update check | ✅ | At launch and once a day, asks GitHub for the latest release. A newer one is announced once, and stays in the settings menu until installed. Downloading opens the browser; nothing installs by itself |
| Install and update | ✅ | Opened from the disk image, the app offers to copy itself to Applications. It quits an older copy first and replaces it; settings and pins stay |
| First launch | ✅ | Starts at login, takes over "Show in Finder" and pins Apps and Explorer at the far left, before any other pins. Done once, so later changes by the user stay |
| Permission prompts | ✅ | The setup window lists Accessibility, folder access, Full Disk Access (optional) and Screen Recording, opens the right System Settings page and shows when each is allowed. Screen Recording appears last, because macOS reopens the app for it. macOS does not let an installer grant them. The window returns when Accessibility is missing, or when the app was reopened before the window was closed |
| Settings | ✅ | One menu, opened by right-clicking an empty part of the taskbar: taskbar size, app exceptions, start at login, features, permissions, uninstall and quit. There is no menu bar icon unless the taskbar cannot start; then the icon opens the same menu without the size. Opening the app again shows the setup window |
| Features window | ✅ | A short list of what the app adds, opened with "Features…" in the settings menu. It opens once by itself, when the setup window is first closed. It covers what users would not find by themselves, not every feature |
| Uninstall | ✅ | In the settings menu. Restores the file manager and the Dock, ends start at login and moves the app to the Trash. Settings are kept |
| Start at login | ✅ | `SMAppService`; no privileged helper |
| Restore macOS on quit | ✅ | Put back the Dock settings. ⌘Tab needs no repair |

## UX decisions

- **Start menu:** none.
- **Taskbar buttons:** one per app, icon only. Hovering shows window previews, and resting on a preview shows that window at full size where it sits, over a dimmed screen (not for a minimised window); clicking an app with several windows opens the same previews as a picker.
- **Taskbar order:** one row on a grid. Any button, pinned or not, can be dragged to another place, including empty places further right, which leaves a gap before it. A newly opened app joins right of the rightmost button and keeps its place until it closes. An app that closes without being pinned gives up its place, and the buttons after it shift left. A crowded bar gives up gaps before its buttons shrink. Pinning or unpinning an open app leaves it in place; an app pinned from Explorer that is not open joins the far right. After a restart of the taskbar, pins come first in their saved order, then other open apps.
- **Taskbar look:** clear macOS Liquid Glass with a soft dark tint across the full width, with square edges. The active app has a faint rounded plate and a line in the accent colour; other open apps have a short, faint dark line. Window previews use the same glass.
- **Taskbar size:** Small (30-point icons in a 48-point bar), Medium (40 in 60, the default), Large (48 in 70), or any icon size from 30 to 80 points with the slider.
- **Recycle Bin:** always at the right end of the taskbar, and last in Explorer's navigation pane. A click opens it in Explorer, the right-click menu empties it, and files dropped on it are deleted. Deleting inside it is permanent and asks first. It has no "Restore": Undo in Explorer brings back what Explorer deleted, and other items are dragged out.
- **Browser profiles:** each profile gets its own button and can be pinned separately, as if it were a separate app.
- **Spaces:** the taskbar is identical on every Space. It shows all pinned apps and all apps with open windows, whichever Space they are on. Clicking a window on another Space switches to it.
- **Pinning apps to desktops:** the right-click menu of an app has "Pin to This Desktop", "Unpin from Desktop 2" when it is pinned, and "Show on All Desktops". They appear when there is more than one desktop. Open windows move at once, and the app opens on its desktop the next time it starts. The choices are saved where the Dock keeps its "Assign To" setting, so earlier assignments show up.
- **Browser profiles on desktops:** macOS can only pin a whole browser, so Better Mac remembers a desktop for each profile. When the taskbar opens a pinned profile, it switches to that desktop first and opens the window there. A browser that was not running starts without its usual window, so only the clicked profile opens. Windows that are already open, or that the browser opens itself, stay where they are. Pinning a profile removes the macOS pin of the whole browser.
- **macOS Dock:** hidden while the taskbar runs, and restored when it quits.
- **Finder:** can be pinned like any app. When it is not pinned, it has a button only while a Finder window is open.
- **Red button:** quits any app when its last window closes. Finder only closes the window. Other exceptions are added by the user from the settings menu.
- **Shortcuts:** fixed, not configurable.
- **Quitting from the taskbar:** the right-click menu has Quit. For Finder, which macOS always keeps running, Quit closes all its windows. The close button on a preview works like the red button, so closing the last window quits the app.
- **Bottom edge:** maximised and snapped windows reach 6 points under the taskbar, which stops the resize pointer appearing along the boundary.
- **Taskbar extras:** no clock or status icons; the macOS menu bar has them.
- **Displays:** the taskbar appears on the main display only.
- **Snapping:** drag a window to the left or right edge for a half, a corner for a quarter, or the top edge to maximise. There are no snapping shortcuts.
- **Explorer look:** started from Windows 11's File Explorer, which is a reference and not a rule. It has tabs in the title bar, the address bar, the command bar, the navigation pane, yellow folders, pale blue selection, Windows column names, file types and sizes in KB, and a status bar. The one appearance option is text size: Small (13 pt), Medium (14 pt, the default), Large (15 pt) or Extra large (17 pt), from the View menu or with ⌘+, ⌘− and ⌘0. Small icons grow with the text; large icons keep their size.
- **Name clashes:** folders with the same name are joined. For files, one question covers all of them: replace, skip or keep both.
- **Dropping files:** moves on the same drive and copies to another drive. Option copies, Command moves.
- **Explorer keys:** Return opens the item; F2 renames it, as does a slow second click on the name.
- **Preview pane:** off at first. A button at the right end of the command bar, the View menu or ⇧⌘P turns it on in every window. Explorer remembers that and its width.
- **Explorer start:** reopens at the last folder.
- **Folder views:** each folder keeps the layout and sorting it was last given, by its path. Other folders show Details sorted by name, or the view last chosen with "Apply to all folders" in the View menu, which also replaces the views of single folders. Hidden items are one setting for every folder.
- **Three-finger tap:** in a file dialog, opens the path box with the last copied path filled in; the user presses Return. In an Explorer window, turns the address bar into selected text.
- **Name:** Better Mac. Explorer keeps its own name. Bundle identifiers and the settings folder still say "macdesktop", because permissions and settings follow them.

## Build order

Each stage is usable on its own and retires an existing tool. Its 🧪 items are prototyped at the start of the stage.

| Stage | Delivers | Retires | Prototype first |
|---|---|---|---|
| 1 | Window management, and the window tracking that later stages use | Hammerspoon script, BetterTouchTool gesture | None |
| 2 | Taskbar with previews | Sidebar | Reserving taskbar space; telling browser profiles apart; finding and activating windows on other Spaces |
| 3 | File cut and paste in Finder | Command X | None |
| 4 | ⌘Tab window switcher | Built-in app switcher | None |
| 5 | Explorer and path paste | Bloom | Three-finger tap |
