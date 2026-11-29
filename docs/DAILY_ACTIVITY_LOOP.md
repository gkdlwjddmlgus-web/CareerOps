# Daily Activity Loop — Phase 0/1 prototype

## Goal
Reuse CareerOps tasks to receive a daily plan and eventually return completed
and outstanding items. Keep the Android app offline-first, with no credentials,
backend, ChatGPT conversation scraping, or paid API requirement.

## Current branch scope
- Version 1 JSON interchange contract and a standalone decoder with validation.
- Unit test source; NOT RUN (Flutter/Dart SDK unavailable in this session).
- No database schema change, no task mutations, no UI or release changes.
- Base: develop at 72321ea. Existing v0.1 physical-device verification remains
  a prerequisite for integrating into a release; Learning Hub remains separate.

## Draft input format (synthetic example)
```json
{
  "schemaVersion": 1,
  "kind": "careerops.daily_plan",
  "date": "2026-12-01",
  "tasks": [
    {
      "externalId": "example-20261201-01",
      "title": "예시 학습 작업",
      "category": "STUDY",
      "priority": 2,
      "dueAt": "2026-12-01T18:00:00+09:00"
    }
  ]
}
```

- date is the intended scheduled calendar date (Asia/Seoul for plan generation).
- category matches existing GENERAL / STUDY / JOB. App development, business
  and other categories currently map to GENERAL; no new categories yet.
- priority 0/1/2 = low/normal/high. A dueAt may be null or omitted.
- Deadline input accepts seconds and optional fractional seconds, Z or +09:00,
  and is normalized to UTC. Unknown additional fields are ignored in v1.
- externalId must be stable across revisions and unique in a payload.
  Generate a new ID only for a genuinely new task; do not derive it from title.
- Empty tasks is valid and never means delete previously stored tasks.
- Decoder is all-or-nothing: malformed entries do not yield a partial plan.
- The decoder has no access to device data or storage.

## Next implementation gates
1. Run dart format, flutter analyze, flutter test and existing baseline checks.
2. Add paste/import preview and explicit confirmation from Home; no write on preview.
3. Define persistent externalId-to-local task ID mapping, migration and backup support.
   Import atomically in a transaction. Repeated plans must not create duplicates.
   Preserve completion and manual edits; show conflicting revisions for review.
   Missing incoming items must never trigger deletion. A failed import rolls back.
4. Reuse task checkboxes and calendar. Add a completion export JSON containing
   original externalId, local status, date and completion timestamp when known.
   No automatic outbound upload or personal data in repository.
5. Copy/export to ChatGPT manually in MVP. ChatGPT provides JSON alongside the
   PDF; PDF remains human-readable. Fully automatic synchronization is not
   implemented and requires separately verified transport, authorization and design.
6. Physical-device validation, migration/backup/restore regression and signing
   with the original private key before release. No merge/tag/release in Phase 0/1.

## Acceptance checks (future integrated app)
Valid, malformed, empty, duplicate, revised and overlapping plans; canceled
preview; repeat import; local completion preservation; rollback; time zones;
backup/restore; offline operation; export and reimport review. Do not mark any
runtime test PASS until actually executed.

## Phase 2 implementation (unreleased)

- Home entry point and a dedicated paste/preview/confirm screen implemented.
- Schema 2 on this branch adds a SQL-only daily_plan_links table (global external ID, unique nullable task ID, original date). Existing generated Drift entities are unchanged. Foreign key SET NULL retains deletion tombstones.
- Import uses a transaction and rechecks preview before insert. Only new IDs are written. Existing, differing and deleted tasks are skipped. Local completion and edits remain authoritative. Conflict resolution is manual in existing task editor; no remote overwrite. No heuristic title matching: legacy/manual tasks without IDs may resemble imported items.
- JSON backup includes links. Schema-1 backups remain restorable with empty links; identity cannot be reconstructed from legacy data. Schema-2 backups must not be restored on v0.1. Schema 2 may conflict with the Learning Hub branch: reconcile migration numbering before merging.
- Seven database test cases added; all Flutter execution, formatting, migration-from-real-v1 and device checks NOT RUN. No APK, no merge, no release. Export and automated sync remain future phases.

## Phase 3/4 (unreleased)
- Home links to result export. Date-scoped preview and explicit clipboard copy; no upload or API credentials. Export includes tasks from original plan date, current scheduled date, or completion date in KST. Manual tasks have null externalId, deleted imported tasks retain only original date/ID. Status is a current snapshot, not an event log. Future scheduled date relative to original selected date is DEFERRED if incomplete. Past-day uncompleted manual tasks moved away cannot be recovered from current state.
- Added result and reconstructed v1 migration test sources; not run yet. Date filtering and snapshot semantics require runtime verification.
- Debug APK uses .qa applicationId suffix, leaving the production install and signing key untouched. QA installation tests fresh data; real production upgrade with original signing key remains a separate gate.

## CI incident 2026-11-29
Run 46217495658: SDK and dependencies PASS; analyze FAIL (94 diagnostics), tests/build skipped. Root: programmatic JS string replacement interpreted Dart regex terminal dollar plus quote as a replacement token, splicing the original suffix into backup_service.dart. Repaired the truncated regex, removed duplicate suffix and corrected four flow-control lint sites. Use replacement callbacks or literal slicing for future edits. Runtime verification pending rerun.
