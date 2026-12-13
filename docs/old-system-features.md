# Features of the old eFundaSA (EduSaaS) and where they land

Checked on 2026-12-13 in `C:\eFundaSA\old\eFundaSA`. The old PHP code is ionCube-encrypted, so this list comes from the
admin menu (`edusaasteach/resources/views/layouts/menu.blade.php`), the controller names and the view folders,
not from reading the code. The old Provider web app (`eFundaSA-Provider-App`) is a website template with placeholder text,
so it adds no features. The 2021 support emails list what never worked: **parenting** and the **mobile apps**.

Legend: ✅ done · 🔜 planned step · 📌 later phase

| Old feature (menu name) | What it is | New eFundaSA |
|---|---|---|
| Organisations, Orgusers, Members, Manage Users | Many schools/businesses, their people | ✅ Steps 1–3 (organisations, roles, invites, student numbers, codes) |
| SSO | Single sign-on | ✅ Step 3b (Google, Microsoft/Teams, per-organisation sign-in policy) |
| Courses, Crslessons, Assign Course, Usercrs | Courses, lessons, enrolment | ✅ Steps 3c–5 |
| Userlessons | Learner lesson progress | ✅ Step 5 (complete, x of y, offline) |
| Crstags, Tags | Course tags | ✅ CAPS tags (Step 4); free tags 📌 |
| Parenting (never worked in the old system) | Parents follow their children | 🔜 Step 6 |
| Gradings | Marks and grade scales | 🔜 Step 7 reports + 📌 assessments |
| Dashboard | Admin overview | 🔜 Step 7 |
| Crsgroups | Sections/modules inside a course | 📌 Course structure |
| Crscats, Categories | Course categories (catalogue) | 📌 Course catalogue |
| Course Clone | Copy a course | 📌 Course tools |
| Crsnotes | Learner notes on lessons | 📌 Learner tools |
| Crsupdates, Announcements | News for a course / organisation | 📌 Communication (with WhatsApp/push) |
| Discussions | Course discussion forum | 📌 Communication |
| Conversations | Direct messages | 📌 Communication (POPIA: minors need care) |
| Emailsends, Campaigns | Bulk email / marketing | 📌 Communication |
| Awards, Userawards | Badges | 📌 Achievements |
| Certificates | Course certificates (PDF) | 📌 Achievements |
| Scorm Data (Scormvars) | SCORM packages from other tools | 📌 Content import |
| Pricings, Sales, Invoices, Orgpayments, Currencies, Withdraws | Udemy-style selling, invoices, payouts | 📌 Payments (needs a South African payment provider; decide later) |
| Settings, Siteblocks | Branding and website blocks per organisation | 📌 Organisation branding / public page |
| Get Started, Plan, Pay, Orgsearch | Self sign-up of an organisation, plans | 📌 Onboarding and subscriptions |
| Mobile apps (never worked in the old system) | Android/iOS apps | ✅ Flutter app runs on Android, iOS, Windows, macOS, web |
