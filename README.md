# Sapphire

A minimalist, keyboard-first college cockpit for Omarchy and SICSR. Built with Qt Quick (`Qt 6`) to unify your daily gist, SICSR timetable & exams, 75% attendance tracking, study studio, unified web portal, student profile, and fullscreen Hyprland study alarms in one pure-black workspace synced with your live Omarchy desktop theme.

## Features

- **Gist (`1`)** — Next-class countdown, one-key check-in (`Space`), daily schedule + attendance status pills (`P` / `A` / `Off`), study alarms, upcoming deadlines, AI Gmail gist summary, and focus timer.
- **Timetable (`2`)** — Weekly Mon–Fri / Mon–Sun schedule with **SICSR MRBS live sync** (`latest`, `semester`, or `week` window automatically including `EXAM` slots), `.ics` import, and Moodle iCal feed sync.
- **Courses (`3`)** — **Attendance Guard** (`Safe to skip N` / `Attend N more`), expandable **Syllabus Tracker** (`TODO` → `DOING` → `DONE` with bulk paste), **Papers & Docs** indexing (`xdg-desktop-portal` file/folder picker + one-click PDF side-by-side), and per-course sliders.
- **Study Studio (`4`)** — Markdown notes with live preview (`Ctrl+S`), **PDF Side-by-Side** viewer (`QtQuick.Pdf`), auto-extracted `Q:/A:` and `::` flashcards with spaced-repetition active recall, and 7-day **Focus Analytics**.
- **Portal (`5`)** — Persistent `QtWebEngine` session for **Moodle**, **Gmail**, **Google Classroom**, **Drive**, **Docs**, and **SICSR Timetable**, with live Gmail DOM extraction, Moodle official attendance scraping (`view.php?mode=2&sesscourses=all&id=10139&view=5`), and AI API summarization.
- **Profile (`6`)** — Student & institution identity card, personal/program metadata, academic KPIs grid, enrolled course standing, and `.md` profile summary export.
- **Blu AI (`7` / `B`)** — Sapphire's crystalline baby-blue mascot, interactive course teacher, and schedule optimizer: digests your Moodle attendance (source of truth), SICSR timetable, syllabus units, Markdown notes, local PDFs (`QPdfDocument`), flashcards, deadlines, and Gmail notices into study briefs and 1-click conflict-free timetable + alarm blocks.
- **Alarms & Kinetic Takeover** — 5 synthesized PCM WAV sound profiles (`Harmonic Chime`, `Digital Pulse`, `Deep Beacon`, `Exam Klaxon`, `Zen Pentatonic`), multi-backend playback (`pw-play`/`paplay`/`aplay`), rapid peripheral-vision perimeter scanners & sonar pulse takeover, and Hyprland workspace focus.
- **Global Command Palette (`Ctrl+K`) & Settings (`P`)** — Jump anywhere across tabs, courses, PDFs, portals, or actions, or customize layout density, monochrome bone accents vs live Omarchy theme, and sync rules.

## Keyboard Shortcuts

| Key | Action |
| --- | --- |
| `1` – `7` | Switch between Gist, Timetable, Courses, Study Studio, Portal, Profile, and Blu AI |
| `B` | Toggle Blu AI quick drawer |
| `Ctrl+K` | Open global command palette |
| `Space` | Check in to next class, toggle first pending task, or flip flashcard |
| `N` | Add task, timetable slot, course, or note for the active tab |
| `F` | Start or pause the focus study timer |
| `M` / `E` | Open Moodle or Gmail inside Sapphire Portal |
| `P` | Open Settings (General, Goals, SICSR, Portals, AI Mail Gist, Alarms) |
| `W` | Toggle weekend columns in Timetable |
| `J` / `K` | Step selection in Courses, Notes, or Flashcards |
| `/` | Search course notes |
| `Ctrl+S` | Save active note and sync `Q:/A:` flashcards |
| `Ctrl+Z` / `Ctrl+Shift+Z` | Undo / Redo |
| `?` | Toggle keyboard shortcut overlay |
| `Q` / `Ctrl+Q` | Quit Sapphire |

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

Install Qt 6 Core/Quick/Controls/WebEngine/Pdf (`>= 6.5` recommended):

```sh
# Arch Linux / Omarchy
sudo pacman -S --needed base-devel qt6-base qt6-declarative qt6-webengine qt6-wayland xdg-desktop-portal libnotify

# Ubuntu / Debian (24.04+)
sudo apt install build-essential qt6-base-dev qt6-declarative-dev qt6-webengine-dev qt6-pdf-dev \
  qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-pdf qml6-module-qtwebengine

# Fedora
sudo dnf install gcc-c++ make qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwebengine-devel libnotify
```

## Build, Test, and Install

```sh
./bin/test
./bin/build
./bin/install
```

## Authors

- **yugamakharia** ([@YUG4M](https://github.com/YUG4M))
- **TwistedVision518** — Pranav Praveen ([@TwistedVision518](https://github.com/TwistedVision518))

## License

MIT — see [LICENSE](LICENSE).
