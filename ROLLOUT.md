# DGRL rollout guide

This revision changes sign-in and student creation. Deploying only the client will interrupt account creation. Existing users need the identity checks below before cutover. Earlier documentation describing automatic administrator creation, password storage or startup seeding is obsolete.

## Verify in isolation

Run from the repository root with Flutter, Node 22, Java and Firebase CLI available.

```sh
flutter pub get --enforce-lockfile
flutter test --no-pub
dart analyze lib test
npm ci --prefix functions
firebase emulators:exec --project demo-dgrl --only auth,firestore "node functions/check.cjs"
```

The emulator check uses synthetic accounts and invokes the function handler directly. It does not deliver mail. For a manual client test run the Auth, Firestore and Functions emulators together with the same project ID as the Flutter configuration. Start Flutter with --dart-define=USE_FIREBASE_EMULATOR=true and use --dart-define=EMULATOR_HOST=10.0.2.2 on Android emulator. Seed test identities in the emulators. Automatic demo seeding is disabled.

## Before live rollout

1. Back up Firestore, Firebase Authentication identities, current rules and indexes. Compare the proposed rules and indexes with the deployed ones. Merge any additional collections and indexes in use. Test in staging first.
2. Enable email/password authentication. Use a verified administrator account with a private password. Assign the admin boolean custom claim using a trusted Admin SDK environment, preserving other claims. Rotate the old administrator password and revoke legacy sessions. Sign in again with the administrator email. ADMIN is an alias configurable via --dart-define=ADMIN_EMAIL=... .
3. Verify every existing student's institutional email and Auth UID independently. Students must have a matching Auth identity, a lowercase bdu-prefixed student_id, a document named with that ID, and email equal to the ID followed by @bdu.edu.et. Resolve missing or conflicting UIDs before migration. Remove legacy password fields from Firestore and rotate predictable passwords via email setup. Do not export plaintext passwords. Clear old client caches on shared devices.
4. Resolve duplicate course codes after trimming and uppercasing, including mixed-case legacy records. Align course references in grades and registrations. Check that every course has positive integer credits and that every student's grades are unique by course and semester. Confirm historical scores use additive components totaling at most 100. Missing or ambiguous credits suppress the GPA.
5. Review the functions runtime, project billing, email quotas and reset templates. Release the createStudent callable in us-central1, merged indexes and reviewed rules in coordination with the new client. Check delivery with a test mailbox. If delivery fails after creation use Forgot Password, since retrying creation rejects the duplicate.
6. Test admin login, student setup, logout and device restart, two distinct student accounts, profile edits, imports, notifications and PDF export before enabling normal access. Existing student deletion removes a Firestore record only. Handle Auth account retirement separately. If reverting, coordinate client and backend versions and keep password-based Firestore access disabled.

## Import format

Use .xlsx files with a header row on each sheet. Keep columns in this order. Format IDs as text to preserve leading zeros.

- Students use student_id, full_name, department, batch, phone, age, sex. The last five are optional. Use a positive integer if supplying age.
- Courses use course_code, course_title, credit_hours, instructor, semester, department. Department is optional. Course codes are unique across semesters.
- Grades use student_id, course_code, mid_score, assignment_score, final_score, semester. Explicit zeros are valid. Blank marks are rejected.

Review skipped rows before submitting. Each record is saved independently with up to four submissions in progress. A failed row does not roll back other records. Course and grade imports use deterministic document IDs and check for earlier auto-ID records. Resolve mixed-case legacy keys before enabling imports.

## Student portal

The responsive student shell reads existing course and grade records. Grades determine the dashboard course count. The portal keeps the existing sign-in, administration and semester PDF flow.

Deploy the reviewed Firestore rules alongside these client changes. The new feeds require administrators to supply data. No external sample grades or user identities are imported.

- academic_events uses title, type and date (YYYY-MM-DD). Supported types are Exam, Deadline, Holiday, Registration, Result and Event.
- attendance uses student_id, date, course_code and status (present, absent or late).
- announcements and clearance_requirements use title and message.
- Students submit pending course_registrations and clearance_requests. Administrators open Student services from the bell in the admin dashboard to review requests, publish calendar events and announcements, record attendance, and reply to students. Validate capacity, semester and eligibility before activating a registration. Student submissions never grant course access.
- Approving a new registration grants channel membership in the same transaction. For verified legacy enrollments, provision course_channels/{courseCode}/members/{authUid} in Firestore. Remove the document to revoke access. Course codes used as paths must not contain slashes. Only members and administrators can read course_messages. direct_messages is a student-to-administration thread per student_id. Administrator replies use student_id, title, message and created (timestamp).
- Run flutter test --no-pub and the emulator checks above before release.

## Conversations and reports

Administrators select two linked student accounts for a direct chat or more for a study group under Student services. Only the listed members may read conversation_messages. Review membership when accounts change. Administration messages use a separate direct_messages thread. Grade alert dismissal is local to the signed-in student on that device.

The PDF Report page generates an all-semester transcript for printing and download. Native devices open their share sheet. The single-semester export remains available. Reports use the institution's configured grade scale. The client does not digitally sign transcripts.

## Account settings and profile photos

- Set `--dart-define=SUPPORT_EMAIL=...` to the institution's support desk for both account requests and password reset help. The existing project contact remains the fallback.
- Local photo testing needs Firebase Storage on port 9199 alongside Auth, Firestore and Functions. Run `firebase emulators:exec --only auth,firestore,storage --project demo-dgrl "node functions/account-check.cjs"` with those ports free to verify ownership, allowed image metadata and the profile write batch.
- New images use `profile_pictures/{authUid}/{filename}` and a 5 MB limit. Before deploying, compare storage.rules with any active bucket rules and preserve required paths for existing files. Older flat paths are outside the new rules. No old files are migrated or deleted automatically. Treat tokenized photo URLs as private links.
- Verify password recovery delivery with an authorized test mailbox and test profile updates in staging before releasing. The emulator does not deliver real email.

## Release builds

The web emulator and release builds use different output directories. The Firebase Hosting configuration points to `build/release-web`. Run these checks from the repository root before staging.

```sh
dart analyze lib test
flutter test --no-pub
node --test functions/validation.test.cjs
flutter build web --release --no-pub --output=build/release-web
node tool/check-release.cjs
```

Supply the intended ADMIN_EMAIL and SUPPORT_EMAIL values with Flutter build defines if they differ from the defaults. Inspect the selected Firebase project before any deployment. The release check is a static asset and endpoint check. It cannot verify live authentication, delivery of email, access rules, or the availability of deployed functions.

For local browser tests, run the emulator suite with Auth, Firestore, Functions and Storage enabled, then build with `flutter build web --no-pub --dart-define=USE_FIREBASE_EMULATOR=true --dart-define=EMULATOR_HOST=127.0.0.1`. Serve `build/web` on the loopback interface. Keep this directory separate from Hosting.

### Android

The existing Firebase Android registration uses `com.example.grade`. Confirm the package ID with the release owner before distribution. Changing it requires matching Firebase configuration. Local HTTP traffic is enabled for debug and profile builds only.

The Gradle release configuration reads the ignored `android/key.properties` file. It uses storeFile (absolute or relative to android), storePassword, keyAlias and keyPassword. Keep credentials and signing material out of Git and distribution archives. Without that file release output is unsigned. Verify a signed build on a test device before publication.
