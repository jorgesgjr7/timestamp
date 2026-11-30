# TimeStamp – Figma frames

PNGs are 2x (e.g. 680 px wide = 340 pt frame). `-dark` variants for dark mode.

| File | Frame (pt) | Notes |
|---|---|---|
| 01-empty-list | 340 × 520 | **Implemented from Figma** (node 1:28). "Welcome!" header, gear menu, stopwatch art, "+ New Project" pill |
| 02-project-list | 340 × 520 | **Implemented from Figma** (node 2:3415). Project cards with the system app icons of the tracked apps |
| 03-new-project | 340 × 520 | **Implemented from Figma** (node 1:1095). Per-phase apps with the Tools / Utilities tabs |
| 04-project-time | 340 × 415 | **Implemented from Figma** (node 17:79). Compact: active (or first) phase as a digital display card + "See All" pill. Previously: phase cards + comparison, "Finish task…" pinned at the bottom, lock icon in the header |
| 05-project-notes | 340 × 520 | Note composer + list with timestamps and thumbnails |
| 06-settings | 340 × 520 | Idle warning, data integrity status, deleted-projects log, data folder |
| 07-idle-prompt | 380 × 131 | Floating window, separate from the panel (height follows the text) |
| 08-project-history | 340 × 520 | Finished tasks, with the average saved across them |
| 09-edit-project-locked | 340 × 520 | Edit form after the first play: phases, apps and tags read-only, lock notice on top |
| 10-delete-confirm | 340 × 520 | Replaces the form: type the project name to enable "Delete forever" |
| 11-finish-task-confirm | 340 × 520 | **Implemented from Figma** (node 21:237). Expanded: every phase as a display card (non-active ones blurred with "Start Section") + "Finish Task" pill; the inline confirmation still replaces the pill |
| 12-integrity-warning | 340 × 520 | Orange banner (about 44 high) above any screen when the data file was modified |
| 13-restart-phase-confirm | 340 × 520 | Inline panel replacing the pinned button: reason menu (required), Cancel, "Restart phase" |
| 14-edit-project-add-app | 340 × 520 | Locked project: phases and existing apps are read-only (lock icon, no "−"), the ✏️ stays enabled so apps can be added; new apps count only from the moment they are saved |
| 15-app-drawer-chooser | 340 × 509 | The "Select apps to track" drawer on its own: app row, Suggested chips, and the inline "Add App" list with search (component reference; in the app this scrolls inside the form) |
| 16-new-project-phase-completed | 340 × 520 | Form after tapping Done: phase 1 is named and has apps, so it is tinted with a check; phase 2 has apps but no name yet |
| 17-edit-project-add-phase | 340 × 520 | Locked project with a phase added during the task: existing phases are read-only (faded ❌), the new phase is editable and removable until Save |

04-project-time also shows the phase-card states for restarts: a restart icon button (arrow.counterclockwise) next to play while the phase can still be restarted, and an orange line "Attempt 2 of 2 · attempt 1 was 00:50:00 (reason)" once it has been. After that the restart button disappears (limit: 2 attempts per phase per task).

Restart reasons (fixed list): Forgot to pause · Started the wrong phase · Interrupted by something urgent · Technical problem.

The edit form for an unlocked project is the same layout as 03 plus a "Delete" button.

## Shared measurements
- Panel: 340 × 520, padding 12, footer (gear + "Quit") ~33 high with a Divider above.
- Cards: radius 8, padding 10, spacing between cards 6–8.
- Type: SF Pro. Screen title = Headline (13 bold); phase time = SF Mono 26 semibold; supporting text = Caption (10–11) secondary.
- Segmented control "Time | Notes | History": ~200 wide, below the header.
- Thumbnails: 60 × 60 (note list), 52 × 52 (draft), radius 6.
- Idle window: padding 16, width 380, icon moon.zzz.fill (indigo).
- App tags (Tool / Util.): capsule, caption2, 20% tint (blue for Tool, gray for Util.); in the form each tag is 48 wide under a phase-name column header (52 wide).
- Average card (History): green 12% tint, radius 8.
- Integrity banner: orange 15% tint, full width, padding 8, triangle icon (orange) + caption text.
- Menu bar icon: SF Symbols `timer` (idle) and `record.circle.fill` (recording), ~18 pt.

## Figma-driven screens (01–03)
- Padding 20 on all sides, no footer: the gear in the header opens a menu with Settings and Quit TimeStamp.
- Screens 04–13 still use the earlier layout (with footer) until they are designed.
- Assets (SVG) live in `Assets/` and are copied into the app bundle: `gear.svg`, `stopwatch.svg`, `todo-list.svg`.
- App icons are never bundled: they come from the system (NSWorkspace) for each tracked app.
- **Dark mode** follows the system. Light = the Figma values. Dark uses the Figma variables where they exist (Text/Icons = white 85%, BG White and Field -> the macOS window and text backgrounds) and standard macOS system colors for everything the variables don't cover (cards, button fills, borders, labels).
- The gear and stopwatch SVGs are single-color black, so they are tinted at runtime (black in light, white in dark). The asset files are unchanged. The to-do icon keeps its exported colors.
- `*-dark.png` files are the dark renders of every screen.

## App picking (changed after the "window closes" bug)
- Opening the system file picker took focus from the menu bar panel, which closed it. Picking now happens inside the drawer, with no second window.
- Suggested chips: Tools = Figma + the Adobe apps installed on the Mac; Utilities = Slack and Google Chrome. Only installed apps are suggested.
- "Add App" expands an inline, searchable list of installed apps (/Applications, /System/Applications, ~/Applications and the Adobe folders). The form scrolls to it when it opens.
- Completed phase: name typed + at least one app + drawer closed with Done. Style: Controls/Tint at 10% fill, 50% border, check icon at the right.

## Update: new-project design v2 (node 1:1095) + bottom fade
- Space between the "Project Phases" header and the first row: 16 (was 8). Drawer padding: 16 × 12. Drawer subtitle: 10 pt.
- New divider between the drawer title and the Tools / Utilities control: `Assets/divider.svg` (262 × 0.5, #E2E2E2 in light, system separator in dark).
- The ✏️ button is enabled in every state and does the same as clicking the phase name: it opens that phase's apps drawer (before starting, and add-only after the first play).
- Bottom fade: the pill button sits on a 98 pt bar (28 pt gradient above the button, 20 pt below). The gradient goes from transparent to the panel background (BG White), so scrolled content passes behind the button. Used on the project list and the new/edit project form. The scroll content keeps 90 pt of bottom inset so the last item can scroll clear of the button.

## Update: add phases during a project
- A started (locked) project accepts new phases through Edit Project > "+ Phase": add-only, maximum 4 in total. Existing phases keep their name, apps and tags; the first phase stays the comparison baseline.
- A new phase starts at zero, is marked "Added during the task" (orange caption on its card) and is logged as `phase_added`.
- Reports: the PDF marks it with † (phase table, result and a footnote), the CSV adds a `phase_added` row and flags the savings rows, and History notes it per finished task.
- Finish task clears the mark: the phase becomes a normal phase of the next task.

## Digital display cards (04 and 11)
- Card #2f2b39, 1 pt border #b6b6b6, radius 8; display well #1c1c1c; gold #a19574; labels #a2a1a4.
- Clock font: **Digital Numbers** (66 pt HH:MM, 24 pt seconds, 12 pt per-app time). Fonts in `Assets/` are bundled by `build.sh` and registered at launch (`LCD.family`). Order: Digital Numbers (Figma), then DS-Digital Bold (`Assets/DS-Digital-Bold.ttf`, currently the only one in the repo), then a monospaced system font. The negative tracking from the design is applied only to Digital Numbers.
- Toolbar icons are the ones the app already had (play / pause / stop / restart), per the Figma annotation.
- The segmented "Time | Notes | History" control is now in the Figma frames (21:360 / 21:396): centered, 24 high, active segment #0d6fff with white text, separators only between inactive neighbours. The export / edit buttons are still not in the frames and were kept on the right of the header.
