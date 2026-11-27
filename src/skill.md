---
name: sapphire
description: >
  Manage the user's college workspace in Sapphire from the command line: check
  today's classes and due assignments, inspect 75% attendance safety margins,
  check study goals/flashcards/syllabus progress, sync SICSR timetables, or
  trigger class/deadline alarms.
---

# Sapphire CLI

Sapphire stores semester courses, weekly timetable slots, 75% attendance records,
syllabus units, assignments/exams, notes, flashcards, study sessions, alarms, and
document links in `~/.local/share/sapphire/data.json`.

## Commands

- `sapphire today --json` — Today's classes, daily study goal progress, and upcoming deadlines.
- `sapphire attendance --json` — Attendance percentage, skip/attend margin, and syllabus progress per course.
- `sapphire study-stats --json` — Focus minutes today vs goal, streak, weekly history, syllabus %, and flashcard counts.
- `sapphire alarms --json` — List configured study and class alarms.
- `sapphire sync-sicsr [--batch CODE] --json` — Sync weekly schedule from `time-table.sicsr.ac.in`.
- `sapphire check --json` — Validate data file and report overdue tasks or low-attendance courses (exits 1 on warnings).
- `sapphire add-task --title "<title>" --course "<code-or-id>" --due YYYY-MM-DD [--kind Assignment|Exam|Quiz] [--json]` — Add a deadline atomically.
- `sapphire import-ics <file.ics> [--json]` — Import Moodle or college `.ics` events into deadlines.
- `sapphire export <out.json> [--json]` — Export semester data atomically.
- `sapphire notify [--minutes 15] [--json]` — Send desktop notifications and fire due alarms.
- `sapphire open [file.ics]` — Launch the desktop GUI (optionally importing a calendar file).
