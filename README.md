# Loom production & efficiency tracker

An offline Android app for powerloom and handloom sheds. Log each loom's shift: the
**pick counter reading or metres woven**, the **weaver**, the **warp beam**, and the minutes
it stood idle for each **reason** (warp breaks, power cut, no weaver, beam change and so on).
The app works out **loom efficiency**, ranks **why looms stand idle**, shows the **output
trend**, and tells you roughly **when each beam runs out**. There is no account, and the data
stays on the phone.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) ·
explainer site: <https://sreenivas-sadhu-prabhakara.github.io/loom-production-efficiency-tracker/>

## What it does

- **Setup once.** Looms with their set speed (picks per minute), weavers, and each warp beam
  as it is gaited: beam number, sort, warp length and picks per inch (PPI).
- **Log per loom, per shift.** Date, shift (Day / Night / General), hours the loom was meant to
  run, weaver, beam, picks *or* metres (with a beam chosen, the other is worked out through its
  PPI), and idle minutes per reason. A new log starts from that loom's last one. Figures update
  as you type; the same loom, day and shift cannot be logged twice.
- **Day view.** Every loom with what it logged today, the shed's efficiency, metres and idle
  time for the day.
- **Report** for today, 7, 30 or 90 days, for the whole shed or one loom:
  efficiency, utilisation and running efficiency against the same number of days before;
  day-by-day efficiency and metres; the idle-cause Pareto (minutes, share, running total,
  number of stops, looms hit) including the unlogged loss; idle time by who has to act;
  looms lowest efficiency first; weavers; weaver hours over the limits; beam progress.
- **CSV export** to the clipboard: the full production register, and the report.

## Who it's for

Powerloom and handloom shed owners and supervisors in India who see the day's picks on a
whiteboard but not the efficiency of each loom or the pattern behind idle time. One
supervisor's phone, carried down the shed, holds the whole record.

## The rules it implements

| Rule | Formula / behaviour | Where |
| --- | --- | --- |
| Capacity | rated ppm × scheduled minutes | `lib/domain/efficiency.dart` `Totals.capacityPicks` |
| Loom efficiency | picks ÷ capacity | `Totals.efficiency` |
| Utilisation | (scheduled − logged idle) ÷ scheduled | `Totals.utilisation` |
| Running efficiency | picks ÷ (rated ppm × running minutes) | `Totals.runningEfficiency` |
| Unlogged loss | (rated ppm × running min − picks) ÷ rated ppm, per log | `Totals.unloggedMin` |
| Picks ↔ metres | cm = picks × 2.54 ÷ PPI, rounded half up | `cmFromPicks()`, `picksFromCm()` |
| Idle-cause Pareto | minutes per reason + unlogged, descending, share and cumulative | `idlePareto()` |
| Beam run-out | (length − woven) ÷ average cloth per day over the last 7 output days, rounded up | `beamProgress()` |
| Weaver hours | per day: longest log per shift, shifts added; per Monday–Sunday week: days added | `weaverDayMinutes()`, `hoursFlags()` |
| OSH Code, 2020 — s.25(1)(a): 8 h a day, from 21 November 2025 ([Gazette text](https://dgfasli.gov.in/public/Admin/Cms/AllPdf/OSH_Gazette.pdf)) | default daily limit for the hours flag on days from 21 November 2025, **editable — check your State's rules** | `Settings` in `lib/domain/model.dart` |
| Factories Act, 1948 — s.54: 9 h a day, up to 20 November 2025 (repealed by s.143 of the Code) | daily limit for the hours flag on days before 21 November 2025, or the limit you had saved | `Settings` in `lib/domain/model.dart` |
| 48 h a week — s.51 of the 1948 Act, and rule 69 of the OSH (Central) Rules, 2026, from 8 May 2026 ([PRS summary](https://prsindia.org/billtrack/the-occupational-safety-health-and-working-conditions-central-rules-2026)) | default weekly limit for the hours flag, **editable — check your State's rules** | `Settings` in `lib/domain/model.dart` |
| OSH Code, 2020 — s.2(1)(w), from 21 November 2025 ([Gazette text](https://dgfasli.gov.in/public/Admin/Cms/AllPdf/OSH_Gazette.pdf)) | explained in the docs only: 20+ workers with power (40+ without) makes the shed a factory, unless State law set another number before the Code; up to 20 November 2025 it was 10+ (20+ without) under s.2(m) of the 1948 Act. 10+ workers is an establishment that must be registered | `docs/index.html` |
| Udyam registration | Udyam Registration Number stored, shape-checked (`UDYAM-XX-00-0000000`), printed on every CSV | `looksLikeUdyam()`, `lib/domain/export.dart` |

For one log, efficiency = utilisation × running efficiency, and the scheduled minutes split
exactly into productive time, logged idle time and unlogged loss. Picks, minutes and
centimetres are `int` throughout; ratios are formed only for display. Each log keeps the loom
speed it was made at, so re-rating a loom does not rewrite history.

### Worked example (a unit test in `test/efficiency_test.dart`)

Loom 7 at 180 ppm, 12-hour shift (720 min), beam B-101 at 60 PPI. Idle: warp breaks 45, power
cut 60, weft breaks 15 min. Counter: 97,200 picks.

Capacity 129,600 picks, so **efficiency 75.0%**; utilisation 600 ÷ 720 = 83.3%; running
efficiency 90.0%; cloth 41.15 m. Lost minutes, biggest first: power cut 60, unlogged
60, warp breaks 45, weft breaks 15 (= 180 = 720 − 540 productive minutes).

## Install and run

Flutter 3.44 or newer (Dart 3.12).

```sh
flutter pub get
flutter run                 # on a connected Android phone or emulator

flutter test                # efficiency, Pareto, beams, hours, model, storage, CSV, widgets
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
```

Only the Android platform folder is included. For iOS, run `flutter create --platforms=ios .`
first; the Dart code has nothing platform-specific.

### Code layout

```
lib/domain/   pure Dart, no Flutter imports (a test enforces it)
  reasons.dart     the idle reasons and who acts on each
  model.dart       Loom, Weaver, Beam, Entry, Settings, Shed, and every rule on changes
  efficiency.dart  totals, Pareto, per-loom / weaver / day, beam progress, hour flags
  format.dart      exact parsing of picks, metres and hours; days; display
  export.dart      CSV (spreadsheet-formula-safe)
lib/data/     one JSON document in shared_preferences, and the ChangeNotifier store
lib/ui/       day log, entry form, report and setup screens
test/         unit tests per rule and a widget test of setup → log → report
docs/         the explainer site published with GitHub Pages
```

### Dependencies

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `shared_preferences` | The smallest well-known on-device store. The record is one small JSON document. |
| `flutter_lints` | Lint rules, development only. |

No HTTP, analytics, crash-reporting or state-management package. The app makes no network
calls and the release Android manifest declares no internet permission.

## Scope and accuracy: what it does NOT do

- **It does not read the loom.** No sensor or counter connection; it knows only what was typed.
- **Not a statutory register.** It is a production log. It does not produce the employee, wage
  and attendance registers that replaced the Factories Act ones (Forms I, IV and IX under the
  [central wage rules of 8 May 2026](https://www.taxmann.com/post/blog/wages-central-rules-2026-code-on-wages-chapter-wise-guide/),
  or your State's version), and the hours flag is based on logged loom shifts, not attendance. It files nothing with anyone.
- **Hour limits are editable defaults**: 8 h a day (9 h for days before 21 November 2025) and
  48 h a week. Most sheds follow their State's rules under the OSH Code, 2020, and those are
  still being issued: check them. The Code's limit is for establishments, which for a weaving
  shed means 10 or more workers. Overtime is paid at twice the wage rate (s.27); the central
  rules count it above 8 h a day for daily-paid workers and above 48 h a week for others. Weeks run Monday to Sunday.
- **A record saved before this update keeps its saved limit** (usually 9 h) until you decide.
  The Log, Report and Setup screens say it is out of date since 21 November 2025, with one
  button to take 8 h and one to keep yours. No log is changed either way.
- **Udyam number is shape-checked only**, not verified with the Udyam portal (no network calls).
- **Efficiency is against the set speed** you enter for the loom. If the loom actually runs
  slower, running efficiency reads low and the gap shows as unlogged loss.
- **Logs without a pick count and without a beam** are left out of efficiency (their idle time
  still counts in utilisation), and their metres are missing from totals; the report says how many.
- **More picks than possible** in the running time is flagged, not capped; that log's unlogged
  loss is taken as zero.
- **Woven metres are cloth, not warp.** Crimp means a beam runs out a little before woven
  metres reach its length; the run-out estimate is a guide.
- **Fixed idle-reason list**; scheduled time excludes rest breaks by design (enter the time the
  loom was meant to run).
- **A saved record the app cannot read** opens as an empty shed with a red notice, and a copy of
  the unread record stays on the phone. The app has no screen to repair it.
- **No sync, no backup.** Log the whole shed on one phone and copy the CSV regularly. Clearing
  the app's data loses the record.
- **English-only interface. Android only** as shipped.

MIT licensed.
