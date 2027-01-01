# OmaTasks for Todoist

Your Todoist day in the Omarchy bar, with a native Quick Add a shortcut away.

![OmaTasks for Todoist in the Omarchy bar, naming the next task, with the panel open on Today. The tasks, projects and labels are sample data.](preview.png)

**Today · Inbox · Upcoming · All · Quick Add · Edit · Multi-select · Drag to reorder · Notifications**

A compact list that puts your tasks first. Open the bar panel to plan your day,
complete a task, or change its details. Press **Alt+Space** to capture something
new with projects, labels, dates, priorities, and reminders.

Everything follows your Omarchy theme. Adjust the panel size, grouping, sorting,
and filters from inside the panel. Tasks sync directly with Todoist's API.

## Install

```sh
omarchy plugin add https://github.com/crmne/omatasks.git --enable
```

### Requirements

- Omarchy Quattro with its Quickshell shell and Hyprland.
- A Todoist account and its personal API token.

No extra packages or Todoist CLI are required. Requests to Todoist are made by
the system Python's standard library (`Fetch.py`); Hyprland manages the
shortcut, standard shell utilities save your local settings, `wl-paste`
(wl-clipboard, included in Omarchy) reads the clipboard when you paste, and the
system Python with `python-gobject`, also included in Omarchy, sends
notifications. Node.js is only used for development tests.

## Connect

Click the **Todoist icon** in the bar. Setup appears **inside that panel**:

1. Open Todoist → **Settings → Integrations → Developer**.
2. Copy your API token. The panel links directly to [Developer settings](https://app.todoist.com/app/settings/integrations/developer).
3. Paste the token into the password field with **Ctrl+V** and select **Connect**.

The token is validated before being saved. It lives in `$XDG_CONFIG_HOME/omarchy-todoist/token` (normally `~/.config/omarchy-todoist/token`) with mode `0600`, inside a `0700` directory. It is sent to the credential writer and to the request helper through stdin, and to Todoist through an HTTPS authorization header. It is never stored in `shell.json`, command arguments, or this repository. Display and notification preferences, pinned projects, and the tab the panel was left on, are stored in `views.json` beside it. Task data stays in memory.

Temporary sync failures retry automatically after 5 seconds, with increasing delays up to five minutes. Cached tasks stay visible and your account stays connected. Use **Retry now** in the error banner to try immediately; Todoist rate limits still apply. Failed task changes retain their existing explicit retry behavior.

The settings button opens panel size, account, shortcut, and time format settings inside the panel. Under **Settings → Time format**, choose **24-hour** (the default) or **12-hour (AM/PM)** for task times in the bar, task list, details, and notifications. The recap time field accepts both `08:00` and `8:00 AM` and shows the value in the selected format. Disconnect clears the saved token and account data.

### Text fields and the clipboard

The task name, description, search, date, duration, panel size, token, and
shortcut fields are drawn by the plugin from key events rather than by Qt's
text inputs. An editable Qt text input reads the clipboard every time another
application changes it, even when you never paste, so OmaTasks uses none.

- Type, move with **←/→** (**Ctrl** for words), **Home/End**, and **↑/↓**
  between lines of the task name and description. **Shift** with these extends
  a selection.
- **Backspace** and **Delete** remove a character, or a word with **Ctrl**.
  **Ctrl+A** selects everything, so typing replaces it. **Ctrl+U** clears the
  field, **Ctrl+Z** undoes, and **Ctrl+C/X** copy and cut a selection (not in
  the token field). Click to place the caret.
- **Ctrl+V** or **Shift+Insert** pastes. Only then is the clipboard read, by
  `wl-paste` in a separate process, stopped after two seconds and 4096 bytes.
  Control characters are removed, and line breaks become spaces in
  single-line fields.
- Dead keys, compose sequences, and input methods (IME) are not supported in
  these fields. Keys that type a character directly work, including accented
  letters on keyboard layouts that have them.

Task lists, both task editors, menus, and settings use the desktop's native UI
font (for example, Adwaita Sans). They use proportional text independently of
the bar's terminal font. OmaTasks has no separate font setting.

## Quick add

The default shortcut is **Alt+Space**, matching [Todoist’s macOS Option+Space shortcut](https://www.todoist.com/help/todoist/features/use-keyboard-shortcuts-in-todoist-Wyovn2). Change it under **Settings → Quick add shortcut**, then select **Apply**. Conflicting shortcuts are rejected with the existing action's name. Leave it empty to disable it. The plugin saves your preference and registers it again when the shell starts or Hyprland reloads; no manual binding is needed.

You can also right-click the bar widget. Before connecting, this opens setup in the bar panel. Once connected, it opens a compact task editor in the center of the screen. The list’s inline editor and the shortcut window share the same QML component.

Examples:

```text
Buy milk
Review the proposal tomorrow at 10am p1
Book a table Friday #Personal @errands
```

Tasks go to Inbox unless you choose a project. Inline additions in Today start with today’s date; project groups preselect their project.

- Type **#** for projects, **@** (or **%**) for labels, **/** for sections, **p1–p4** (or **!!1–!!4**) for priority, **+** for an assignee in a shared project, **!** for reminders, or **{** for deadlines.
- Choose suggestions with **↑/↓**, then **Enter** or **Tab**. Escape dismisses the picker first.
- Click the property chips to change them; **×** removes a selection. The **…** button reveals reminders, deadlines, sections, and assignees.
- **↓** from the task name opens Description. **Ctrl+Enter** submits from Description; Enter in the task name submits when no picker is open.
- Recognized shortcuts stay highlighted in the task name and update the property chips as you type or paste. Dates use Todoist's red inline highlight; priorities use their red, orange, or blue highlight. The same behavior applies to the popup and inline editor. Long task names wrap.
- Todoist's Quick Add API uses the official apps' parser when saving. Live previews recognize common English dates and times, relative dates, recurrence, projects, sections, priorities, labels, assignees, reminders, deadlines, and durations on timed tasks. Other date expressions and account languages still go to Todoist unchanged. **No date** removes Today's default schedule. Reminder availability follows your Todoist plan.

The layout follows Todoist’s [Quick Add design comparison](https://www.todoist.com/help/todoist/product-updates/a-cleaner-simpler-quick-add-june-29-PuIpiLmLh), with Omarchy’s theme and the desktop's UI font. See Todoist’s [Quick Add guide](https://www.todoist.com/help/todoist/features/use-task-quick-add-in-todoist-va4Lhpzz) and [API syntax reference](https://developer.todoist.com/api/v1/#tag/Tasks/operation/quick_add_api_v1_tasks_quick_post) for its input syntax.

**Escape** closes. A failed request preserves the text so you can retry. Dismissing quick add also preserves its draft for the next opening; Cancel discards it. These drafts last for the shell session.

<details>
<summary>Quick Add and project picker</summary>

<img src="preview-quick-add.png" alt="The Quick Add overlay in the middle of the desktop, recognizing a date, priority, project and label as you type. Sample text." width="640">

<img src="screenshots/quick-add.png" alt="Quick Add with a date, priority, label, and project" width="560">

<img src="screenshots/quick-add-picker.png" alt="Choose a project directly in Quick Add" width="560">

</details>

## Using the panel

- Click a task's circle to complete it right away (changes apply optimistically and sync in the background, rolling back on failure). Todoist advances recurring tasks to their next occurrence.
- Type into the quick-entry bar at the top of the panel (or press **a** / **n**) to add tasks without scrolling. Press **Enter** to add and keep typing, or click **+** to open the full task composer.
- Click a task for its full description, date/time, recurrence, duration, deadline, priority, labels, project/section, assignee, reminders, and subtask progress. Long text wraps, and only vertical scrolling is enabled.
- Inside the detail popup, use the quick date (**Today**, **Tomorrow**, **Next wk**, **No date**) and priority (**P1**–**P4**) buttons for one-click updates, or click the title, description, or any property row to edit it directly. Hover a task row in the list and click **✎** to jump straight into editing.
- **Ctrl-click** tasks to select or deselect them, then **right-click** a selected task (or choose **Actions…**) to act on the selection. **Ctrl+A** selects every task in the current filtered view; **Escape** or **Clear** clears the selection. Right-clicking an unselected task selects just that task. Selected tasks are highlighted, including appearances in multiple label groups.
- The task menu supports completion, Today/Tomorrow/Weekend/Next Monday, custom dates and recurrence, removing dates, priorities, deadlines, adding reminders, moving to a project or section, duplication, copying task links, and deletion with confirmation. Quick date choices retain existing recurrence and time; custom date expressions replace the schedule. Duplication includes active subtasks and task properties, without comments or reminders. Parent/subtask selections are processed together for completion, moves, duplication, and deletion. Failed bulk actions offer **Retry remaining changes**, preserving confirmed changes and reusing request IDs for uncertain results.
- Complete tasks and subtasks from the detail popup, or choose **Edit** to change the title, description, project/section, date/recurrence, priority, labels, assignee, deadline, duration, and reminders. **Save** writes the changes; **Cancel** discards the draft. Only changed fields are sent, preserving existing schedules when you edit other fields. Deadlines accept Today, Tomorrow, Next week, or YYYY-MM-DD.
- Each task in the list shows the end of its Todoist ID. Hover it to see the full ID, and click it to copy the full ID. In the detail popup, click the **ID** row or **Copy ID**, which stays visible while you scroll.
- The detail popup links to the parent task, individual subtasks, and comments in Todoist when present.
- Drag a task up or down to reorder it. The insertion line shows where it will land; hold near the top or bottom to scroll. **Escape** or dropping outside cancels. A successful drop selects **Manual** sorting for that tab and saves the order through Todoist's API. Failed saves restore the previous order and show an error.
- Reordering stays within the displayed group. In Inbox it also stays within the same section and parent task. Filters preserve hidden tasks' positions. Today/Upcoming use Todoist's day order; Inbox and All use project sibling order, never the day order. Other clients show the saved order with **Manual** sorting in the corresponding view; their display preferences remain independent.
- Use the display button for grouping and sorting. **Smart** follows date/time → priority → deadline → manual order.
- Project grouping uses the task's own project, with its section shown on the task row. Label grouping lists a task under each of its labels.
- Today includes overdue tasks. Upcoming includes all scheduled tasks, grouped by date. **All** lists every active task, dated or not, grouped by project by default, so tasks without a date outside Inbox have a place; adding a task there sets no date. The default assignee filter is **Me and unassigned**.
- The **Folder** filter in the display menu is a dropdown checklist of your projects, indented by level. Checking a folder checks all its subfolders, and you can uncheck any of them or check several siblings. Subprojects created later join a checked folder automatically. Each tab keeps its own selection on this machine, so a work laptop can show only work folders. A parent shows a dash when only part of its subtree is checked. The filter narrows what a tab already lists: Today and Upcoming only contain dated tasks, so a folder without any appears empty there. Uncheck everything to show all projects again.
- Pin a project, such as a grocery list or a work list, to give it a tab of its own: open the display menu and check it under **Tabs → Pinned**. Pinned projects appear in a row below Today, Inbox, Upcoming and All, in the order you pinned them, and **Ctrl+Tab** reaches them too. A project tab lists every active task in that project, dated or not, and **Add task** there adds to that project. Uncheck the project, or choose **Unpin tab** in the display menu on its tab, to remove it. Pins and each tab's display options are saved in `views.json`. If a pinned project is archived or deleted, its tab disappears.
- To create a project, click the folder button with a plus in the panel header, type a name, and press **Enter** or **Add project**. You can also pick a color and a parent project. The new project appears in the Folder filter and in Quick Add's `#` picker right away. If Todoist refuses it, for example at your plan's project limit, the form stays open with Todoist's message.
- In Settings, search Bar icon for a check mark, task list, star or other symbol. The Todoist logo remains the default.
- Choose **24-hour** or **12-hour (AM/PM)** under **Settings → Time format**. Times in the bar, task list, details, and notifications follow the choice; 24-hour is the default.
- The bar number counts today's and overdue tasks assigned to you or unassigned, and follows Today's Folder filter. Other panel filters and the All tab do not affect it.
- The bar also names what to do next among today's tasks: timed tasks first (one starting within 15 minutes or under way: "Call Ana · in 12m", "· until 10:30", then one you are late on: "· 1h 30m late", otherwise today's next timed task: "· at 14:30"), and when no timed task is left today, untimed tasks due today or overdue in Today's smart order. "+1" means another task is queued. Hover for the full names. When the bar is too narrow, the name is shortened, then left out, so the task never runs into the next part of the bar. Once no task is left for today, the bar shows the number. Change this under **Settings → In the bar**: **Today's count** keeps only the number, and **Icon only** hides it. A vertical bar shows the number.

  <img src="screenshots/bar.png" alt="The bar naming the next task: Review the mockups, at 10:00" width="420">

- **Ctrl+Tab / Ctrl+Shift+Tab** switches tabs. **Tab** moves between controls. **Escape** closes the current editor, menu, or panel.
- **j/k** or **↓/↑** move a highlight through the tasks, as in Omarchy's own panels. **Enter** or **Space** opens the highlighted task's details, **e** opens it directly in edit mode, **x** completes it, **1–4** sets its priority (P1–P4), and **a** or **n** focuses the quick-entry bar. Switching tabs clears the highlight.
- The panel opens on the tab you last used, also after the shell restarts. It starts on Today.
- Middle-click the bar widget, or use **Display → Refresh**, to refresh immediately. Background sync runs every minute.
- Open the panel or Quick Add from a key or a script with `omarchy-shell crmne.todoist`:

  | Command | Does |
  | --- | --- |
  | `toggle` | Opens the panel on the focused monitor, or closes it if open |
  | `show`, `hide` | Opens or closes the panel (`open` and `close` also work) |
  | `quickAdd` | Opens Quick Add, like the **Alt+Space** shortcut |

  For example, in Hyprland: `o.bind("SUPER + SHIFT + T", "Tasks", "omarchy-shell crmne.todoist toggle")`.

<details>
<summary>Task menu, details, and display options</summary>

<img src="screenshots/multi-selection.png" alt="Two selected tasks with the bulk action context menu" width="456">

<img src="screenshots/task-details.png" alt="Task details with completion, editing, date, duration, priority, and labels" width="560">

<img src="screenshots/display.png" alt="Grouping, sorting, and filters in the Display menu" width="340">

</details>

Screenshots use sample tasks. Panel size defaults to **460 × 560px** and is
adjustable in Settings; shorter lists shrink to fit.

Only the active-task list is implemented. Calendar, board, completed-task history, and comment editing are outside this version.

## Notifications

OmaTasks announces your tasks on the desktop from the tasks it already syncs,
so notifications need no extra requests to Todoist. Choose what you get under
**Settings → Notifications**.

<img src="screenshots/notification-settings.png" alt="Notification settings: switches for reminders, task times, deadline warnings and the morning recap, the recap time, and repeat for overdue tasks" width="456">

- **Reminders.** The reminders set on a task in Todoist, before its time or at
  a fixed time. Reminders marked urgent stay on screen until dismissed.
  Location reminders are left to Todoist's mobile apps.
- **At each task's time.** A task with a time is announced when it is due,
  even without a reminder. A reminder at the same moment is shown once.
- **Morning recap.** At 08:00 (8:00 AM in 12-hour mode), or the time you set, one notification lists
  today's tasks in Smart order, how many are overdue, and deadlines in the
  next three days. If you are away from the computer, or it is off, the recap
  waits until you are back. **Show the recap now** sends it immediately.
- **Deadline warnings.** At recap time, a deadline tomorrow gets its own
  notification, and a deadline today gets one that stays on screen until
  dismissed.
- **Repeat overdue tasks.** Off by default. Choose every 1, 2, or 4 hours to
  be reminded again about a timed task that is still open on the day it was
  due.

Task notifications have **Complete**, **Snooze 15 min**, and **Open** (the
panel) buttons. Snoozes last until the shell restarts. Only your own and
unassigned tasks are announced. Reminders that came due more than ten minutes
before you were at the computer, or before the shell started, are not
replayed.

Notifications are sent over D-Bus by `Notifier.py`. Task names reach it through
its standard input, never its command line. It escapes the body, which
notification servers read as markup. It records what it has shown
in `$XDG_RUNTIME_DIR/omatasks`, so reloading the shell does not repeat this
morning's recap, and clears those records after two days.

## Network

OmaTasks talks only to `https://api.todoist.com`. Each request runs in a short
`Fetch.py` process that receives the request and token on its standard input,
never its command line or environment, does not follow redirects, and gives up
after 20 seconds. Every request opens its own connection, so a connection left
dead by suspend, a Wi-Fi drop or a VPN change cannot block later ones, and when
one address does not answer within 4 seconds it moves on, alternating between
IPv6 and IPv4. A failed sync is repeated once before any error is shown. A
change is repeated only if it provably never left the machine: if it may have
reached Todoist, you see the error and retrying uses the same request ID, so
nothing is applied twice. It reads at most 16 MB of each response and then stops, so a
broken or compromised server cannot fill the shell's memory; a larger answer is
reported as an error and the sync retries later. Task data stays in memory.
Synced text is always shown as plain text, so a task name cannot load an image
or anything else from another server.

## Remove

```sh
omarchy plugin remove crmne.todoist --yes
```

Use **Settings → Disconnect** before removal if you also want to clear the saved
API token. Otherwise the token and display preferences remain in
`$XDG_CONFIG_HOME/omarchy-todoist` (normally `~/.config/omarchy-todoist`) for a later
reinstall. The plugin unregisters its quick-add shortcut when it unloads.

## Development

Clone the repository and run `./install` to copy it into the local plugin
directory. Existing installations are backed up before replacement. If the shell
retains a cached QML component, run `omarchy restart shell`.


```sh
node --test tests/*.test.cjs
./tests/check-bar
./tests/check-drag
./tests/check-composer
./tests/check-project
./tests/check-all
./tests/check-pinned
omarchy plugin validate .
```

Tests cover task selection, Smart/manual order, nested groups, time zones, incremental sync, request cancellation, recurring completion, retry IDs, and error handling. Reorder tests cover filtered tasks, duplicate label groups, sibling boundaries, fractional keys, batching, rollback, and retries. Text field tests cover editing, word deletion, selection, line wrapping, surrogate pairs, and clipboard cleaning, and fail if any QML file uses a Qt text input or reads the clipboard outside an explicit paste. Quick Add tests cover token boundaries, scoped pickers, escaped names, description serialization, and date precedence. Edit tests cover preserving recurring schedules, optional-field removal, project moves, deadline validation, reminder syntax, partial Sync failures, and retries. The service tests run its JavaScript methods with controlled HTTP responses; they do not modify a Todoist account. Request helper tests run `Fetch.py` against a local server and check the 16 MB response cap, an endless response, redirects, rate limits, moving past addresses that do not answer, and that failures print no request details. UI and credential-file behavior are checked in Quickshell.

Implementation follows the [Todoist API v1 documentation](https://developer.todoist.com/api/v1/): form-encoded incremental Sync (including `project_add` for new projects), JSON Quick Add, and the task close endpoint. The app's display preferences are local to this plugin.

`./tools/render-preview` regenerates `preview.png`, `preview-quick-add.png` and the screenshots from the real QML components, with a sample service in `tools/preview/` whose requests can never reach Todoist. It renders in the stock Kanagawa theme, generated into a throwaway HOME, so it never shows your account or your theme. The desktop images need a running Hyprland session: the made-up desktop is on screen for a few seconds and never takes the keyboard. The close-ups render offscreen on the GPU.

`check-bar` runs the bar widget, the panel and the task details offscreen with an image tag in every synced field and a local server, and fails if any of them asks that server for an image. A deliberately unsafe Text in the test proves it would notice. It also runs the widget the way a replacement bar such as Station hosts it, with a shell that offers no service, and checks that a click still opens the panel.

`check-drag` runs offscreen QML interaction tests using synthetic tasks and intercepted requests. It checks clicks, keyboard navigation, multi-selection, context menus, bulk actions, deletion confirmation, drops, scrolling, scroll-position retention, and cancellation, without accessing a Todoist account. Bulk service tests cover batching, partial failures, retries, recurring completion, and account changes.

`check-project` opens the New project form in the panel, types a name, and checks the `project_add` command, that the project reaches the Folder filter and Quick Add's `#` picker, and that a refused project keeps the form open, with intercepted requests and no Todoist account.

`check-pinned` pins projects from the display menu and checks their tabs, order, Ctrl+Tab, the tasks they list, that Add task starts in the pinned project, unpinning, and a deleted project, with synthetic data and no Todoist account.

`check-composer` tests both entry points, keyboard autocomplete, typed and pasted
metadata, chip changes, description boundaries, contextual defaults, title
wrapping, highlight placement, proportional UI fonts, text field keys, the
password field, the panel size field, and that no Qt text input is
instantiated, with intercepted submissions. Paste runs against a stand-in
`wl-paste` that sends too much and never finishes, so the test checks both
limits and never reads your clipboard. It never accesses a Todoist account. Capture before/after visual
evidence at 360 and 560px, plus
settings at 420px, in light and dark themes with:

```sh
mkdir -p /tmp/omatasks-input-evidence
TODOIST_CAPTURE_ONLY=1 TODOIST_CAPTURE_STAGE=after \
  TODOIST_CAPTURE_DIR=/tmp/omatasks-input-evidence gpu-lock ./tests/check-composer
```

For a baseline, set `TODOIST_SOURCE` to a separate copy of the earlier revision
and `TODOIST_CAPTURE_STAGE=before`. Captures contain synthetic data only.

<details>
<summary>Before-and-after input and settings screenshots</summary>

These compare the monospace bar font with the native proportional UI font,
using the shell's default bar font and synthetic task data.

| View | Before | After |
| --- | --- | --- |
| 360px, dark | [Before](screenshots/input/before-composer-360-dark.png) | [After](screenshots/input/after-composer-360-dark.png) |
| 360px, light | [Before](screenshots/input/before-composer-360-light.png) | [After](screenshots/input/after-composer-360-light.png) |
| 560px, dark | [Before](screenshots/input/before-composer-560-dark.png) | [After](screenshots/input/after-composer-560-dark.png) |
| 560px, light | [Before](screenshots/input/before-composer-560-light.png) | [After](screenshots/input/after-composer-560-light.png) |
| Settings, dark | [Before](screenshots/input/before-settings-420-dark.png) | [After](screenshots/input/after-settings-420-dark.png) |
| Settings, light | [Before](screenshots/input/before-settings-420-light.png) | [After](screenshots/input/after-settings-420-light.png) |

</details>

Not created by, affiliated with, or supported by Todoist.

The Todoist mark belongs to Doist; its monochrome path is rendered in the bar's theme color. View icons are drawn in QML.

## License

MIT. See [LICENSE](LICENSE).

`ui/Fractional.js` vendors [fractional-indexing v3.2.0](https://github.com/rocicorp/fractional-indexing/tree/v3.2.0), released under CC0, with ES module exports removed for QML.
