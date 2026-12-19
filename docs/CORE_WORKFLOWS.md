# Core workflows and data safety

These are the contracts covered by Package A of the functional audit at `0818398e`. Use a disposable library for replay. A failing synthetic case establishes a code path and says nothing about whether a particular person encountered it.

## Find and edit

- **F03a**. The search check opens the matching library item. The index needs a unique category, provider and external ID, including an explicit linked identity. Known conflicting years disqualify a match. Shared titles and aliases help people find candidates. They cannot authorize deletion. Keep deletion behind the confirmed action on a library item.
- **F04a, F14b**. The editor needs complete details for the current record and server session before saving. Retry failed reads. Keep changes to basic fields made during the read. A back action while a write is pending must leave the form available for a possible retry.
- **F14a, F05a**. Destructive prompts start on Cancel. Leaving Completed can reset tracked progress, including whole seasons. Confirm that consequence before a manual reset. Returning to Completed cannot reconstruct the old counts.
- **F05b, F17a**. The season scale submits an absolute count. Clearing an individual watched episode has separate semantics. Keyboard focus on the promotion notification pauses its countdown. Undo and Keep Status belong to that notification and its originating session.

### Editor round trip

`BaseMediaModule`, `CategoryFieldsModule` and `QuotesModule` supply the workspace draft. Creation uses the corresponding `Create*Payload` and `CreateMediaRequest`. Editing uses `UpdateMediaPayload` and `UpdateMediaRequest`. The request validators run before the handlers. `MediaItemFactory` and `MediaItemUpdater` apply the values inside the existing [persistence boundary](SQLITE_PERSISTENCE.md). Compare the write response with a fresh detail GET and reopen the database. The next edit starts from that detail. Category conversion remains unavailable on existing records.

| Scope | Form → API → saved value | Boundary to check |
|---|---|---|
| All five types, F04b | Status, score, start and finish → `status`, `score`, `startedAt`, `finishedAt` | Scores range from 1 to 10 or blank. Omitted creation dates keep status defaults. Convert picker dates to UTC and display locally. Preserve untouched instants. Use explicit clear flags for an edit. |
| All five types | Notes, names, quotes → `notes`, `altTitles`, `quotesJson` | Omit unchanged data. Empty text and empty collections express intentional clearing. |
| Game, F04c | Platform and hours → `platform`, `hoursPlayed` | Zero hours differs from unknown hours. |
| Book | Author, format, pages or chapter and volume totals → `author`, `format`, `totalPages`, `totalChapters`, `totalVolumes` | Use the controls for the selected format. Preserve unrelated progress. |
| Manga | Author, chapter and volume totals, current volume → `author`, `totalChapters`, `totalVolumes`, `currentVolume` | Zero is a valid current volume. Omit an unchanged counter during a reset. |
| Movie | Duration, studio and anime flag → `durationMinutes`, `studio`, `isAnime` | Keep zero and false. A franchise cannot be silently reclassified. |
| TV | Studio, network and anime flag → `studio`, `network`, `isAnime` | Keep episode duration separate from movie duration. Season edits remain separate. |

## Import and organization

- **F08a**. Rejecting a preview match must leave its sources and alternative titles alone when another row is accepted. Keep explicit merge separate from a skip. The existing Steam last-played exception requires the same linked Steam app. [Import ownership](JOBS_AND_IMPORT.md) covers the commit and later enrichment.
- **F06a**. Only ordinary lists accept manual links. Rules determine smart membership. A stale selection or matching import folder name must never produce an invisible manual membership.
- **F09a**. Custom CSV and JSON carry page and episode counts. A flat series count fits in one season. Only the full backup retains the original season structure and files. A repeated import must respect the chosen duplicate policy.

## Profiles, jobs and storage

- **F16a**. The prefilled token belongs to the saved scheme, host and effective port. A new origin requires explicit credentials. Test both forms with disposable endpoints and record only whether headers matched. Never log header values.
- **F16b**. Loss of observation cannot establish an outcome. Show uncertainty and advise refreshing the library. A later real server event can resolve it. A temporary transport error alone cannot establish failure.
- **F18a, F18b**. Check destination writability even without migration. Keep the prior bootstrap configuration on a rejected target. After an accepted restart, recheck the active directory before reporting success. Retry the check without reposting the storage selection. [Settings ownership](SETTINGS_OWNERSHIP.md) distinguishes server paths from device preferences.
