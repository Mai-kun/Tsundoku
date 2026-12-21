# History and repeats

Open a title's detail menu and choose **History and repeats**. Start a repeat explicitly with **Read again**, **Watch again** or **Play again**. A film can instead record another viewing on a chosen day. Check the previous completion and the selected date, especially for two viewings on the same day. Use the usual progress, status, pause and drop controls on the current attempt.

## Status and identity

| Before | Action | Result |
|---|---|---|
| Planned or paused | Begin or resume tracking | Continue the same attempt |
| Any current state | Edit progress, dates or status, including leaving Completed | Existing status and reset rules apply to that attempt. No implicit repeat |
| Completed | Start a repeat | Snapshot the completed attempt. Start a fresh In Progress attempt with the chosen date |
| Completed film | Record another viewing | Archive the previous viewing. Record one completion on the chosen date with unknown start |
| Active or paused repeat | Start another repeat | Conflict. Complete or drop the open attempt first |
| Current repeat | Drop | Retain progress and earlier completions. Current status becomes Dropped |
| Dropped with an earlier completion | Start a repeat | Archive the drop and start another attempt |
| Historical row | Correct dates, completion or applicable counters | Edit that snapshot, without reactivation or synthetic activity |
| Latest repeat | Confirm removal | Restore its immediate predecessor and rotate the write token. No work deletion. Actual logged events from the removed repeat remain unassigned |
| Only attempt, older repeat or incompatible predecessor | Remove | Refuse. Correct historical values individually. Never silently remap changed editions or seasons |

The current row remains the source for cards, searches, recommendations, smart rules and ordinary status filters. A book being reread appears under the current status. Its earlier completion remains visible in History. One work retains one score, personal notes, tags, relationships, covers, linked sources, recommendations and achievements. Custom lists, franchises and logical pagination still address work IDs.

## Ownership and writes

Schema 10 uses the existing media row and children as the sole current projection. Older attempts are terminal snapshots in `ConsumptionCycles` with unique work and ordinal, independent IDs, status, nullable dates and typed JSON counters. Deleting the work cascades. The first attempt uses the work ID until the first switch. New status and progress events carry the associated cycle ID. Pre-existing events retain unknown attribution. Clearing activity removes the log and current dates together. Archived dates are retained.

| Media | Independent tracking | Preserved context |
|---|---|---|
| Books | Current page or existing book unit | Format and totals at capture. No inferred reading sessions |
| Manga | Chapter, volume, child page and chapter counters | Format, child IDs, numbers and totals |
| TV and episodic anime | Season-relative watched counts and statuses | Stable season IDs and totals, episode data and duration. No episode-index conversion |
| Games | Manual hours per playthrough | Steam lifetime hours remain cumulative. Explicit matching Steam merges can advance them. Achievements stay with the work |
| Films and anime films | Dated viewing without artificial increments | Duration and recorded viewing information |

Lifecycle writes acquire the existing SQLite write transaction, compare current identity and revision, then change the archive, live counters, children and events together. Snapshot changes advance the revision. Invalidation follows commit. A stale request conflicts, including a retry after a lost response. Reload before retrying. No request receipts are required for an automatic retry because the client does not retry an uncertain start. Ordinary progress calls carry an opaque generation token. The token changes on every switch, even when Undo restores the original attempt ID. Individual requests remain transactional. A multi-request client correction can require a refresh after partial failure.

| Client operation | Contract |
|---|---|
| Older reads, untouched work writes | Existing shape and semantics with additive fields. No token needed before the first repeat |
| Tracking or full tracking edit after a switch | Echo the current `cycleToken` on media, status, progress and season requests. Missing or stale ownership conflicts. Independent metadata edits remain possible |
| Inspect or start | GET or POST `/api/media/{id}/cycles`. Read up to 100 prior snapshots per page. Send currentId and revision from the response on every lifecycle mutation |
| Edit or remove | PATCH `/api/media/{id}/cycles/{cycleId}` with the full corrected tracking snapshot, or POST to its `/remove` child after confirmation. Read and write permissions, plus delete for removal |
| Older server | Repeat endpoints unavailable. Keep ordinary single-attempt workflows and avoid saving a repeat-aware goal without preview support |

## Counts

| Measure | Rule |
|---|---|
| Library size, rating, franchise and taste | One record per work |
| Ordinary goals and legacy statistics | Current projection. Existing goals retain their completion-year and updated-year fallback rules. Starting or editing a repeat may change current credit |
| Unique completed works | Distinct visible works with a completed attempt in scope |
| Completed cycles | Count each completed attempt once. Lifetime includes undated completions. Year and month require an actual end date |
| Repeated completions | Completions preceded by another completed attempt, even in a different year |
| Activity | Recorded events retain their dates. Chronicle shows current and archived completions, plus optional current starts. Historical corrections adjust date credit without making a new progress event |
| Units | Lifetime snapshot counters include partial and dropped progress. Never add a second copy of the live counters. Viewing minutes are estimates from known durations. Cumulative Steam hours are distinct from manual hours |

Use **Completions and repeats** in Statistics for `GET /api/media/cycle-stats`, optionally with year and month. `GET /api/media/cycle-chronicle` pages lightweight dated headers. New annual goal modes `uniqueWorks` and `allCompletions` are opt-in through `goalCountMode` in the goal query JSON. Preview the proposed change with `POST /api/goals/preview`. Undated completions never receive a fabricated year. A book completed in 2023 and 2024 counts once in each year's distinct goal, once in the lifetime work count and twice in total completions. An unfinished third read adds its pages, without a third completion.

## Portability and safe upgrades

The native ZIP backup carries the complete SQLite state, including IDs, snapshots, events and settings subject to existing encryption and portability rules. Restore replaces a library. Repeating a restore does not append cycles. JSON and CSV are flat table transfers of supported current values only. They cannot reconstruct a repeat history. A duplicate skip or ordinary metadata merge cannot replace repeat tracking. Do not use a table export for rollback.

1. Before a real upgrade, record the installed binary and exact schema. Stop concurrent clients and finish any pending restore. Create a verified compatible backup and keep the previous package. Test restoration in a separate disposable directory before changing the original.
2. Use a copy to verify the existing migration chain through schema 9 and the transactional 10 upgrade. No inferred historical cycles or dates are created. Compare record counts, dates, child progress, relationships, settings, files and event identities. Verify SQLite integrity, foreign keys, startup and restart. Keep pre-existing schema-specific normalization rules in mind.
3. An unconfirmed package trial must not consume a pending restore or upgrade a prior schema. Use a trusted manual upgrade with a validated rollback path. An older client talking to a new server differs from an old server opening a new file.
4. On failure stop the new server and retain its data separately. Restore the verified pre-upgrade backup into a clean compatible directory using the matching previous package. Never lower `user_version` or run an older binary directly against upgraded files. Some older releases lack a reliable future-schema guard. Changes since the backup require separate reconciliation.
5. Real-user rehearsal, release authorization and signing remain separate. Do not use production files for synthetic verification.
