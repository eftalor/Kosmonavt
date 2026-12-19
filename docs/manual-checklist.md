# Manual checklist

What automated checks can't cover: real apps, real screens, and macOS itself. Run it before a release that
changes how windows are tracked. "Expect" is what a person should see. Tick a line only after seeing it.

## Everyday

| | Case | Expect |
|---|---|---|
| [ ] | Open a new window in an app with tabs (Safari, Finder, Ghostty), then tear a tab off | Each new window splits the focused tile; a torn-off tab tiles too |
| [ ] | Launch an app that restores several windows (Safari with 3 windows) | All tile; the border is on the window that really has focus |
| [ ] | Sheets and dialogs (Save, Print, an alert) | They float over their window; nothing re-tiles |
| [ ] | Electron apps (VS Code, Slack, Discord) | Tile like any other app, including windows they open later |
| [ ] | Word (or another app with a minimum window size) | Its tile grows to its size and the neighbours shrink (`make room` in the log); if the screen can't fit it, it keeps its own size; no endless re-tiling; nothing pushed off-screen |
| [ ] | Minimise a tiled window, then bring it back from the Dock | The others close the gap; it tiles again on return |
| [ ] | Hide an app (⌘H), then show it again | Its windows leave and come back to tiles |
| [ ] | Click the desktop | The border goes away |
| [ ] | Click a floating window (MiniDeck, or one floated with ⌃⌥F) | A dashed border; it hides while the window moves and comes back when it stops |
| [ ] | Open and Save panels (⌘O in TextEdit, Save in any app) | Keep their own size; no stray glass rectangle; a document window opened afterwards in the same spot tiles |
| [ ] | ⌃⌥Return on a tiled window, then again | It fills its screen over the others, then goes back to its tile |
| [ ] | Three tiled windows, close one so two are stacked, then ⌃⌥R twice | Side by side, then stacked again; other splits on the screen don't change |
| [ ] | ⌃⌥H, then Esc; ⌃⌥H twice; the menu's Keyboard Shortcuts… then a click elsewhere | The list shows the keys in use (config changes included); each way closes it; the app you were in stays active |
| [ ] | Drag windows onto each other several times | Every drop lands where the preview showed, on the first try |
| [ ] | A typo in config.toml, then Reload Config | "Config error, line N" in the menu; the last working settings stay |

## Spaces and screens

| | Case | Expect |
|---|---|---|
| [ ] | Switch Spaces with the keyboard or the trackpad | Each Space keeps its layout; no border over an empty desktop |
| [ ] | Open and close Mission Control | Nothing moves |
| [ ] | Drag a window to another Space in Mission Control | It leaves its old layout and tiles on the new Space |
| [ ] | Full screen a window (green button), then leave full screen | Others close the gap; on return it tiles again |
| [ ] | Plug in or unplug a display while running | Windows from a removed display tile on the one they land on; no crash |
| [ ] | Switch a screen to Free and back (⌃⌥T) | Free: nothing moves there. Tile: its windows tile again |
| [ ] | Move a window to another screen (⌃⌥← / ⌃⌥→), then type | It fills its new tile fully; the typing goes into it |

## The Mac itself

| | Case | Expect |
|---|---|---|
| [ ] | Lock the screen, wait a minute, unlock | Layouts as before; new windows still tile |
| [ ] | Sleep (close the lid or Apple menu › Sleep), then wake | As above |
| [ ] | "Open at Login" on, log out and back in | Kosmonavt starts and tiles; the menu item has a check mark |
| [ ] | An app hangs (`kill -STOP <pid>` on an app with tiled windows; `kill -CONT` after) | Shortcuts, pause and the other apps keep working |
| [ ] | Quit Kosmonavt, then remove its Accessibility permission, then open it | It asks for the permission and moves nothing; no hang. (Never remove the permission while it runs.) |
| [ ] | Accessibility permission removed while running (only if you're willing) | It stops managing, the menu says so, the Mac doesn't hang |
