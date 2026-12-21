# The eFundaSA app template

One template, many apps: eFundaSA LMS, CatholicSA, Ilapha and the next ones. Each app only changes
its pages, colours and rules. Decision: D31 in `decisions.md`.

## The packages

| Package | Repo | What | Status |
|---|---|---|---|
| `efunda_core` | `TebohoTet/efunda_core` | Shell and navigation, profile menu, admin hub, error logs, streaks and badges, feature flags | **First version** (this step) |
| `efunda_lms` | (later) | Courses, lessons, viewer, progress, reports, so CatholicSA can run courses | Planned |
| `efunda_docs` | `TebohoTet/efunda_docs` | Secure documents (pick, check, watermark viewer) | Exists |
| `efunda_maps` | `TebohoTet/efunda_maps` | Maps, routes, places | Exists, used by CatholicSA |

All live in `C:\eFundaSA\packages\<name>`, each its own git repo. Apps use them like this:

```yaml
efunda_core:
  git:
    url: https://github.com/TebohoTet/efunda_core.git
    ref: main
```

While working on a package and an app together, copy `app/pubspec_overrides.yaml.example` to
`app/pubspec_overrides.yaml` (git ignores it): the app then uses the local folder.

## What each app plugs in

| Template piece | eFundaSA LMS | CatholicSA (today, for comparison) |
|---|---|---|
| Navigation | `EfundaShell`, pages per role (`home_shell.dart`) | go_router bottom tabs |
| Profile menu | `ProfileMenu`: Activity log (admins), Switch organisation, Sign out | `ProfileMenuButton` |
| Error logs | `FirestoreLogSink` → `appLogs` (rules: add only, platform staff read) | `LogService` → `appLogs` |
| Audit | `orgs/{org}/auditLog`, written by Cloud Functions only | `auditLogs` |
| Streaks and points | Server trigger → `orgs/{org}/engagement/{uid}`; app shows `StreakChip`, `EngagementCard` | Worked out in the app |
| Admin hub | `AdminHub`: Super admin (Organisations, Error logs) | `SuperAdminHubScreen` |
| Feature flags | `FeatureFlags`, `FeatureGate` (not switched on yet) | Development flags |

## Pages per role (eFundaSA LMS)

| Role | Pages |
|---|---|
| Owner / admin | People, Courses, Reports, Settings (+ Activity log in the profile menu) |
| Teacher | Courses |
| Learner | Courses, My progress (streak in the title bar) |
| Classroom device | Courses only, no profile menu, Teacher options button |
| Parent | Children (each child's streak, points, badges and courses) |
| Platform staff (claim `platformAdmin`) | + Super admin |

## Still to bring over from CatholicSA

In this order, one step each:
1. Branding and design tokens per organisation (logo, colours) loaded from the database.
2. Feature flags stored per app/organisation, with a Development page in Super admin.
3. "View as" (staff see the app as a learner or parent) and first-run tips.
4. Profile and Settings pages (notifications, delete account: POPIA).
5. Move the LMS into `efunda_lms`; then CatholicSA can add courses.
