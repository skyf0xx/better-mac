> Document structure from BMAD-METHOD (bmad-code-org/BMAD-METHOD, MIT). Written by Hedgehog compressed intake.

# Windows-style Mac desktop: requirements

## 3. Glossary

- **Window**: an on-screen window of another app, with an app, a title, a frame and a minimised state.
- **Saved frame**: a window's size and position before it was maximised or snapped. One per window.
- **Usable area**: the display area below the menu bar and above the taskbar.
- **Taskbar button**: one app, or one browser profile, with zero or more windows.
- **Pin**: a taskbar button that stays when nothing is open.
- **Exception**: an app the red button never quits. Finder is always one.
- **Cut**: files marked to be moved on the next paste. At most one is active.
- **Pane**: one folder view in Explorer. A tab holds one or two panes; an Explorer window holds one or more tabs.
- Taskbar buttons and switcher entries are built from windows. Explorer's file operations use the same cut as Finder. Path paste uses the path copied in Explorer.

## 4. Features

### windows
Maximise, restore, snap and close windows the way Windows does, so Hammerspoon and the BetterTouchTool gesture can be retired.
- When the user clicks the green button, the window fills the usable area without entering full screen.
- When the user maximises an already maximised window, it returns to its saved frame.
- When a small window sits in the top-left corner, it is not treated as maximised.
- When the user double-clicks a title bar or the empty part of the menu bar, the active window maximises or restores.
- When the user drags a window to a left or right edge, an overlay previews the half and releasing snaps to it.
- When the user drags a window to a corner, an overlay previews the quarter and releasing snaps to it.
- When the red button closes an app's last window, the app is asked to quit normally.
- When windows remain open, minimised or on another Space, the red button does not quit the app.
- When the app is Finder or an exception, the red button only closes the window.
- When the user adds or removes an exception from the menu bar icon, it takes effect at once and survives a restart.
- If the app has unsaved work, then its own save prompt appears and cancelling keeps it running.
- If a window refuses the requested size, then it keeps the nearest size it accepts and stays on screen.
- Rule: never force-quit an app.

### taskbar
A bottom bar for launching and switching apps, so Sidebar can be retired.
- When the taskbar launches, the macOS Dock is hidden; when it quits, the Dock returns with the user's previous settings.
- If the taskbar crashes, then the next launch still knows the user's original Dock settings and restores them on quit.
- When the taskbar is running, it shows on the main display on every Space and is absent from full-screen Spaces.
- When a window is maximised, no part of it sits under the taskbar.
- When the user clicks a pinned app that is not running, it launches.
- When the user clicks an app with one window, the window activates, or minimises if already active, or restores if minimised.
- When the user clicks an app with several windows, a preview picker opens.
- When the user hovers over a button, previews of its windows appear; a minimised window shows its last captured image.
- When the user right-clicks a button, they can pin or unpin the app, and add or remove it as a red-button exception.
- When the user changes Space, the taskbar stays the same: it shows every pinned app and every running app with windows, whichever Space they are on.
- When the user clicks an app whose window is on another Space, macOS switches to that Space and the window activates.
- When the user restarts the Mac, pins return in the same order.
- If an app has no windows and is not pinned, then it has no button.
- When Finder is not pinned and has no open window, no Finder button is shown.
- When Finder is pinned and has no open window, clicking it opens a Finder window.
- When two profiles of one browser have windows open, each profile has its own button, which can be pinned separately.
- When the user clicks a pinned profile with no open window, the browser opens in that profile.
- If a browser's profile cannot be identified, then its windows share one button.
- If Screen Recording permission is missing, then hovering shows window titles without images.
- Rule: icons sit on the left; no Start menu, clock or status icons.

### clipboard
Cut and paste for files in Finder, so Command X can be retired.
- When the user presses Cmd+X on files in Finder or on the desktop and then Cmd+V in a folder, the files move there.
- When text is being edited, Cmd+X and Cmd+V behave as normal.
- When something else is copied after a cut, the cut is cancelled and the files stay where they are.
- When a cut has been pasted, pasting again does not move the files again.
- If the destination has an item with the same name, then Finder's own conflict prompt decides.
- Rule: files stay in place until the paste.

### switcher
A Cmd+Tab switcher for individual windows.
- When the user holds Cmd and presses Tab, an overlay lists windows by most recent use, with thumbnails where available.
- When the user keeps pressing Tab, Shift+Tab or the arrow keys, the selection moves.
- When the user releases Cmd, the selected window activates; Escape cancels.
- When the selected window is minimised or its app is hidden, it is restored and activated.
- When the switcher is open, it does not list itself.
- When an app is excluded from the menu bar icon, its windows are not listed.
- When the app quits, the system Cmd+Tab switcher works again; after a crash, the next launch repairs it.
- If windows on other Spaces cannot be listed reliably, then only the current Space is covered.

### explorer
A file manager window for browsing folders.
- When Explorer opens, it shows the last folder and view used.
- When the user selects a folder in the tree, favourites, common folders or drives, the pane shows it.
- When the user switches between list and icon view or sorts by name, date, size or type, the pane updates.
- When the user uses breadcrumbs, back, forward or up, the pane navigates and each tab keeps its own history.
- When the user opens tabs, windows or a split pane, each browses independently.
- When the user presses Return or double-clicks, a folder opens in place and a file opens in its default app.
- When files change on disk, the pane updates without a manual refresh.
- When the user opens a folder from another app, it opens in Explorer where macOS allows it.
- If a folder cannot be read, then the pane says why and stays usable.
- If a drive is disconnected while shown, then the pane moves to the home folder and says so.
- Rule: Explorer works without Accessibility or Screen Recording permission.

### operations
File operations inside Explorer.
- When the user creates, renames with F2, copies, moves or deletes an item, the change happens on disk.
- When the user deletes an item, it goes to the Trash.
- When the user cuts in Explorer and pastes in Finder, or the reverse, the files move.
- When the user drags items between panes, folders or apps, they move or copy as Finder would.
- When the user right-clicks, a menu offers the operations that apply, including Copy path and Open with.
- When a copy or move takes noticeable time, progress is shown and it can be cancelled.
- If the destination has an item with the same name, then the user chooses replace, keep both or skip.
- If an operation fails part-way, then the source files are intact and the message names what failed.
- If a location is read-only, then operations that would change it are unavailable.
- Rule: a move removes the source only after the destination is complete.

### tools
Search, previews and archives inside Explorer.
- When the user types in the filter box, the current folder narrows as they type.
- When the user searches, matches from the folder and its subfolders are listed.
- When the user presses Space on a file, a Quick Look preview opens.
- When the user opens a zip, tar or 7z archive, its contents are listed read-only.
- When the user extracts an archive, its contents go to a new folder beside it.
- If an archive is damaged or password-protected, then a message says so and nothing partial is left behind.
- Rule: extraction never writes outside its target folder.

### paths
Paste an Explorer path into any open or save dialog.
- When the user taps with three fingers in an open or save dialog, the path box opens with the last path copied in Explorer filled in.
- When the user presses Return, the dialog goes to that path.
- When no dialog is in front, the tap does nothing.
- When three fingers move, as in three-finger drag, it is not treated as a tap.
- If no path has been copied, then the path box opens empty.

## 5. Project-wide rules

- macOS 27 on Apple Silicon only.
- File names, contents, window titles and screenshots never leave the Mac.
- Shortcuts are fixed.
- Third-party packages are allowed where they clearly save work. No dependency on another app being installed.
