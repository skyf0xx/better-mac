---
idea: "One native macOS product that gives a Windows-style taskbar, file explorer, window behaviour, switcher and file cut/paste"
goal: "Turn the open branches into concrete decisions before planning"
status: hardened
---

## Locked

- Built for the owner's own use on their own Mac, latest macOS only; edge cases are out of v1
- One good UX with few settings; shortcuts are fixed
- Delivery order, each stage retiring an existing tool: window management (Hammerspoon, BetterTouchTool gesture), taskbar (Sidebar), file cut/paste (Command X), switcher, explorer with path paste (Bloom)
- Taskbar: main display only, no Start menu, no clock or status icons
- One taskbar button per app with previews; browser profiles count as separate apps, falling back to one button per browser
- Finder appears in the taskbar only while a Finder window is open
- Red button quits any app when its last window closes; Finder only closes the window. The user can add exceptions
- Snapping is by dragging to a screen edge or corner only; maximise/restore keeps Ctrl+Option+Cmd+W
- Explorer: Return opens, F2 renames; reopens at the last folder and view
- Three-finger tap in a file dialog opens the path box with the last copied path filled in; the user presses Return

## Rejected

- Public-release work (updater, notarised download, uninstaller, polished onboarding): not needed for one user
- Keyboard shortcuts for snapping: dragging is enough
- A preset list of chat and music apps that never quit: the user adds exceptions as needed

## Weak points

- Reserving taskbar space, Cmd+Tab takeover, three-finger tap and windows on other Spaces rest on private APIs or unproven techniques
- Browser profiles are not in visible window titles; whether Accessibility exposes them is untested
- Chat apps stop delivering messages once the red button quits them, until added as exceptions
