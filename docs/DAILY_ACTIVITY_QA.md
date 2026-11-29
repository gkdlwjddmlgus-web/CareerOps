# Daily Activity Loop QA handoff — BLOCKED until automatic gates pass

Developer owns source, automated tests, CI logs, build and fixes.
User owns physical Android QA and usability acceptance, only after verified QA APK delivery.

## Automated gates
- Dependency installation, Flutter analyze, full Flutter tests, Android debug APK build.
- Confirm QA application ID com.careerops.planner.qa, APK signature and SHA-256.
- No production key in GitHub or cloud CI. Do not uninstall the original app.
- All new test sources initially NOT RUN; update actual status only from logs.
- If a gate fails, return to developer. Do not request physical QA yet.

## Physical QA (synthetic data only)
1. Install separate QA APK, verify original app remains installed and unchanged.
2. Open Home > 일일 계획 가져오기; paste fixture, preview, back out. No tasks added.
3. Repeat preview and confirm, verify count/title/deadline in Home and calendar.
4. Repeat import; no duplicates. Mark one completed; edit another; delete a third;
   reimport same fixture. Completed and edits remain; deleted task not restored.
5. Move incomplete item to next date; verify calendar and original-date export
   marks DEFERRED. Export shows COMPLETED/PENDING/DEFERRED/DELETED as appropriate.
6. Copy JSON and paste into ChatGPT; verify IDs/date/status and no automatic upload.
7. Kill/reopen app; verify data persists. Save QA backup, restore and reimport.
8. Invalid JSON, duplicate IDs and empty plans; no unexpected writes.
9. Check dark mode, large text, keyboard, navigation, offline operation.
10. Existing baseline: timer, learning, job tracking, calendar, reports, notification
    permissions and backup. Use synthetic records.
11. Report step, expected/actual, device OS, screenshot if useful; no personal data.

Production update test is distinct: only after original signer and backup verified.
Do not claim a separate fresh QA install proves production update data preservation.

## Physical QA incident BUG-001 (2026-11-29)
- QA-01: user reported six checks passed; screenshot shows 4 existing, 1 conflict, 0 new, disabled save. Duplicate-prevention UI passed.
- QA-02: user reported Flutter red error `_dependents.isEmpty` after saving edited title. Data persistence unknown. High severity, user QA blocked for edit.
- Suspected lifecycle defect: controller disposed when dialog Future returns, before route transition is fully disposed; save also called setState after pop. Replace with state-owned controller and mounted checks, one successful pop, no post-pop state update. Widget regression test added; exact device assertion root cause requires reproduction/stack trace, not yet verified.

## BUG-002: incompatible QA update signatures
- Physical install refused when updating prior QA package. CI logs confirm same QA application ID and versionCode 1, but certificate digests differ (309ccadb1bc7… vs 272b3ee38821…).
- Dedicated QA JKS only, never the production key. Repository secret CAREEROPS_QA_KEY_B64 is required for CI. Restore into runner temp with restricted permissions; verify pinned public certificate before build and on final APK. No ephemeral fallback; remove runner key after job. Do not publish or commit secret. Local debug builds outside CI may use different signing and must not be distributed as update candidates.
- CI versionCode is workflow run number + 1; compare run numbers when installing. Reruns of a run retain its versionCode. Do not rename/recreate workflow or reset its version numbering without migration review.
- Pinned QA certificate SHA-256: 891dcbbce711ce2a2b7e056e6edc31054ccd0cf13385d9ba99df587562ccd914.
- Initial transition from the old ephemeral signing key still needs one QA-only backup/uninstall/reinstall/restore. Future fixed-key APKs should install as updates if the package and certificate match and versionCode does not decrease. Verify on device with two builds; do not claim update PASS until tested.
- Secret registration requires repository owner action; automatic verification is pending until it is supplied. Do not alter main/develop or release signing.

## Physical QA update (2026-11-29)
- QA-01 7/7, QA-02 5/5, QA-03 7/7, QA-04 user 6/6 and JSON cross-check pass (Nov 29 and Nov 30), QA-05 9/9, QA-06 8/8. Synthetic device data only. BUG-001 retest 6/6 PASS, closed on fixed-key QA build. Fixed-key fresh installation passed; BUG-002 update still pending.
- BUG-003: QA-07 subject creation (api 디자인, defaults) shows red Flutter assertion _dependents.isEmpty; screenshot also shows subject row. Restart persistence not yet verified. High severity; QA-07 blocked. Same premature controller disposal pattern found in subject, unit, manual study record and company dialogs; exact assertion causality not proven. Move to dialog-owned controllers, guarded save and no post-pop setState. Regression tests for focused save/cancel added; CI and physical verification pending.

## BUG-004: company editor fails during position input (2026-11-29)
- User reported `_dependents.isEmpty` while entering job position, before pressing save, on the currently installed QA app. High severity; exact trigger and stack trace not available. Distinct from BUG-003 save-time failure. Company editor is already included in BUG-003 lifecycle refactor; do not claim BUG-004 fixed without physical retest. Add a widget regression for company name → position → region → position focus and text changes, no writes before save, and saved position. This simulates Flutter text input but not physical Android IME composition. CI verification and physical Android retest pending.

## Physical QA update: fixed-key versionCode 7
- User reported BUG-002 4/4 PASS (in-place update and task data retention), BUG-003 5/5 PASS (subject add/edit, unit and manual entry), BUG-004 5/5 PASS (company field entry, focus, save). Closed on QA device; no production update claim.
- QA-07 final device checks: 10/11 PASS, large system font size unverified. Timer, study records, company status, calendar, reports, notifications, dark mode, keyboard, navigation and offline JSON exchange passed.

## BUG-005: restore of pre-company backup leaves company visible
- User reports schedule and study restore appear effective, but LifeMix remains visible after restoring a backup made before company registration. Expected full replacement. QA-05 original limited scope passed; extended company restore case FAIL, overall QA-05 reopened. Actual device DB vs stale display not yet verified.
- Code inspection: raw customStatement DELETE for all tables does not announce changes to Drift query watchers; zero-row backup means no typed insert to trigger refresh. Replace managed-table deletes with typed Drift deletes inside same transaction and retain FK-safe ordering. SQL-only daily_plan_links remains raw, no schema changes. Add live company/event and task/subject empty-restore tests; verify both actual DB and streams, including populated company restore. Exact physical cause and new CI results pending.

## Physical QA update: fixed-key versionCode 8 (2026-11-29)
- CI run 46230887675, source a3ef733c99a658d7433f142070b5e405cbf64753: static analysis clean, 37/37 tests PASS (including both BUG-005 regression tests), APK build and pinned QA certificate/package verification PASS.
- BUG-005 CLOSED: user reported 9/9 PASS on Android, including in-place update, populated backup export, empty backup restore, immediate company and study screen refresh without restart, task/schedule retention, restart persistence, and restoring populated backup again. Earlier paired exports had matching table data despite stale screens, consistent with missing Drift watcher invalidation. QA-05 PASS for tested scope; no claim of exhaustive testing of every table or production update.
- BUG-001 through BUG-005 closed on tested QA builds. QA-07 remains 10/11 PASS; increased system font size not yet verified. UX backlog separate. Production merge/release and event-based ChatGPT notification are not approved or completed.
