# Sapphire

A minimalist, keyboard-first college cockpit for Omarchy. Built with Qt Quick (`Qt 6`) to bring together classes, deadlines, attendance, study materials, and Blu in one workspace that follows the active Omarchy theme.

## Features

- **Gist (`1`)** — Next-class countdown, one-key check-in (`Space`), daily schedule + attendance status pills (`P` / `A` / `Off`), study alarms, upcoming deadlines, AI Gmail gist summary, and focus timer.
- **Timetable (`2`)** — Weekly Mon–Fri / Mon–Sun schedule with **SICSR MRBS live sync** (`latest`, `semester`, or `week` window automatically including `EXAM` slots), `.ics` import, and Moodle iCal feed sync.
- **Courses (`3`)** — **Attendance Guard** (`Safe to skip N` / `Attend N more`), expandable **Syllabus Tracker** (`TODO` → `DOING` → `DONE` with bulk paste), **Papers & Docs** indexing (`xdg-desktop-portal` file/folder picker + one-click PDF side-by-side), and per-course sliders.
- **Study Studio (`4`)** — Markdown notes with live preview (`Ctrl+S`), **PDF Side-by-Side** viewer (`QtQuick.Pdf`), auto-extracted `Q:/A:` and `::` flashcards with spaced-repetition active recall, and 7-day **Focus Analytics**.
- **Portal (`5`)** — Open Moodle inside Sapphire, sign in, and preview attendance before applying it. Google services open in your browser. Official API connections are optional.
- **Blu AI (`6` / `B`)** — Blu is a study companion with separate course conversations and a resizable Study pane. Review and edit generated notes and flashcards before saving, and apply proposed schedule blocks when ready.
- **Student profile** — Identity and academic details live in Settings and remain available to Blu.
- **Alarms & Kinetic Takeover** — 5 synthesized PCM WAV sound profiles (`Harmonic Chime`, `Digital Pulse`, `Deep Beacon`, `Exam Klaxon`, `Zen Pentatonic`), multi-backend playback (`pw-play`/`paplay`/`aplay`), rapid peripheral-vision perimeter scanners & sonar pulse takeover, and Hyprland workspace focus.
- **Global Command Palette (`Ctrl+K`) & Settings (`P`)** — Jump anywhere across tabs, courses, PDFs, portals, or actions, or customize layout density, monochrome bone accents vs live Omarchy theme, and sync rules.

## Keyboard Shortcuts

| Key | Action |
| --- | --- |
| `1` – `6` | Switch between Gist, Timetable, Courses, Study Studio, Portal, and Blu AI |
| `B` | Toggle Blu AI quick drawer |
| `Ctrl+K` | Open global command palette |
| `Space` | Check in to next class, toggle first pending task, or flip flashcard |
| `N` | Add task, timetable slot, course, or note for the active tab |
| `F` | Start or pause the focus study timer |
| `M` / `E` | Open Moodle in Sapphire / Gmail in your browser |
| `P` | Open Settings (General, Goals, SICSR, Portals, AI Mail Gist, Alarms) |
| `W` | Toggle weekend columns in Timetable |
| `J` / `K` | Step selection in Courses, Notes, or Flashcards |
| `/` | Search course notes |
| `Ctrl+S` | Save active note and sync `Q:/A:` flashcards |
| `Ctrl+Z` / `Ctrl+Shift+Z` | Undo / Redo |
| `?` | Toggle keyboard shortcut overlay |
| `Q` / `Ctrl+Q` | Quit Sapphire |

## Moodle attendance

Open **Portal → Review SICSR attendance**, sign in, and let the report return to the [SICSR attendance page](https://lms.sicsr.ac.in/mod/attendance/view.php?mode=2&sesscourses=all&id=10139&view=5). Review the values and course matches before choosing **Apply selected**. Sapphire extracts attendance only from that report. Official Moodle sync can still import coursework and calendar data.

When the report provides percentages or weighted points, Sapphire displays the published value and withholds skip calculations unless session counts are known. Local check-ins are shown separately. Calendar feed and `.ics` imports bring in calendar events only.

Blu chat sends the question and files you attach. The note and PDF actions send the editor text or PDF excerpt named by the action. The coursework brief and planner use academic data for those explicit actions. Context7 is optional and receives only a short technical question.

## CLI & Agent Commands

```sh
sapphire today --json
sapphire attendance --json
sapphire study-stats --json
sapphire alarms --json
sapphire sync-sicsr --batch G --json
sapphire check --json
sapphire add-task --title "Problem Set 4" --course "CS 301" --due 2026-12-02 --json
sapphire import-ics calendar.ics --json
sapphire notify --minutes 15 --json
sapphire export backup.json --json
sapphire skill install --json
```

## Prerequisites (Qt 6)

Install Qt 6 Core, Quick, Controls, PDF, and WebEngine (`>= 6.5` recommended) and the OS keyring helper:

```sh
# Arch Linux / Omarchy
sudo pacman -S --needed base-devel qt6-base qt6-declarative qt6-webengine qt6-wayland libsecret xdg-desktop-portal libnotify

# Ubuntu / Debian (24.04+)
sudo apt install build-essential qt6-base-dev qt6-declarative-dev qt6-pdf-dev qt6-webengine-dev libsecret-tools \
  qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-pdf qml6-module-qtwebengine

# Fedora
sudo dnf install gcc-c++ make qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwebengine-devel libsecret libnotify
```

## Build, Test, and Install

```sh
./bin/test
./bin/build
./bin/install
```

On Arch or Omarchy, `./bin/package HEAD` builds from a committed revision and writes the package, source revision, and checksums under `build/packages/`. The local development launcher may point at `build/sapphire`; verify the package separately from that launcher.

Before upgrading, close running Sapphire processes and keep a private copy of the Sapphire data directory. The first schema 3 write preserves the previous profile as `data.json.pre-v3`. To roll back, restore the earlier binary **and** its matching profile copy. Keep schema 3 profiles away from older builds. For an unreadable profile, restore a valid export from Settings. Sapphire keeps the original as `data.json.unreadable`.

## Authors

- **yugamakharia** ([@YUG4M](https://github.com/YUG4M))
- **TwistedVision518** — Pranav Praveen ([@TwistedVision518](https://github.com/TwistedVision518))

## License

MIT — see [LICENSE](LICENSE).
