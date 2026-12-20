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
