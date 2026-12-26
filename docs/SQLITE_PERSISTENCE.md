# Library SQLite ownership

The server registers one scoped `AppDbContext` per unit of work. It owns and disposes its SQLite connection. Use `OpenConnectionAsync(ct)` when a command needs an open connection. Keep commands and readers local to their operation. Pass the caller's existing transaction through related writes. Never share a scoped connection between workers.

## Opening and initializing a library

Schema 10 adds repeat history without rewriting the existing current attempt. See [consumption cycles](CONSUMPTION_CYCLES.md) for the transaction, compatibility, counting and rollback rules.

- Every open, including a direct Dapper open or a reopen of a retained connection, checks `user_version` before applying connection settings. Unknown newer or negative versions fail closed. Keep the no-checkpoint protection for incompatible WAL files.
- Foreign keys, synchronous mode, busy timeout, page cache and memory mapping belong to each open. The context registers Unicode search and source matching functions. A repository operation uses the open connection without reapplying these settings.
- Application startup calls `EnsureSchemaAsync` before serving requests. WAL selection belongs to that library. Migration runs only when needed and stamps the supported revision after success. A repository read cannot bootstrap a missing schema.
- Staged restore uses its explicit initialization path without opting the staged file into WAL. Keep the backup journal, schema rejection, archive verification and restart recovery together. Search cache and offline database connections have separate lifetimes and settings.

### Franchise confirmation during upgrade

Published schema 3 stored automatic and manual memberships identically. On the path that adds `IsUserConfirmed`, the server leaves every franchise and both membership fields in place. Zero means no recorded confirmation. The migration keeps pending and dismissed proposals and mirrors group rejections to member keys while the group is inactive.

For a same-category set of two or more, the original franchise ID identifies a review in the existing suggestion table. Its target is null and its score is zero because no matcher confidence was recorded. Ordinary proposal checks still apply. The original ID and exact stored member set, including hidden rows, establish membership evidence under the write lock. Acceptance or manual selection of that exact set confirms the original group without rewriting positions. Other manual selections follow normal grouping rules. Mixed-category sets and singletons remain stored as individual, unconfirmed titles. Existing confirmation flags are never inferred from names, categories, cover choices or timestamps.

This corrects the unpublished schema 5 transition without changing schema 10. Intermediate databases with the marker keep their flags. A schema 10 startup skips migration. A previous destructive development upgrade cannot be reversed without intact pre-change data or independently verified links and positions. See [manual upgrade and rollback](RELEASE_RUNBOOK.md#manual-schema-3-upgrade-and-rollback).

## Writing and reading

Keep media, seasons, progress and history in their existing transactions. See [import reconciliation](JOBS_AND_IMPORT.md#import-ownership) and [settings ownership](SETTINGS_OWNERSHIP.md) for cross-store operations. Continue explicit deletion of dependent rows for historical libraries whose foreign keys may lack cascading actions. The Dapper.AOT module attribute and explicit value conversions remain required.

Flat library pages and totals share `AppendMediaFilters` for type, anime flags, status, promoted categories, Unicode search, linked sources and duplicate review. Keep ordering, limits and offsets on the row query only. The HTTP client uses `X-Total-Count` to decide when to stop. A cold read binds rows, TV seasons and count to the same deferred SQLite transaction. If a count expires independently, read the page and count together again. A warm filtered total can serve other offsets in the same list version. If that version changes while loading a page, count within the open snapshot. Finish the transaction before loading cover preferences and mapping DTOs.

An overlapping request can finish on the earlier snapshot. An invalidation makes that version inaccessible to subsequent requests. OFFSET paging across requests remains live and can shift after an intervening write. Clients refresh their library revision after mutations. This contract assumes writers use the server's invalidation paths.

### Deletion and files

`DeleteMediaHandler` calls `DeleteMediaWithCoverAsync` on the scoped context. `DeleteMediaItemAsync` delegates to that same operation for callers needing a row count. Within a single SQLite write transaction, delete history, seasons (including episode data), manga volumes and list memberships, then delete the parent and obtain its actual cover via RETURNING. Linked sources and match data stored on the parent disappear with it. A missing parent, error or cancellation before commit rolls back the operation. Category reset retains one transaction for the entire selection, including its expected-count checks.

Both paths clear a deleted preferred franchise member and retire pending suggestions containing deleted IDs before commit. Neither reference has a cascading foreign key. Keep dismissed decisions and surviving franchise records. A late metadata UPDATE matches zero rows and enforced foreign keys reject an orphan season. Job claims still belong to the job manager. The deletion boundary excludes prior edits to another title during an explicit duplicate merge.

After commit, invalidate the list and both statistics projections before optional file cleanup. Check surviving local references once per batch when cleanup candidates exist. Preserve shared legacy covers and per-title folders referenced by another cover or gallery. A failed reference query leaves candidates in place. File operations run outside SQLite. Interruption, sharing or an I/O failure can leave unused files. A reference created after the check or an in-flight download can race cleanup. There is no filesystem rollback or automatic orphan sweep.

For individual cover and gallery deletions, persist the changed gallery and active poster first. Invalidate the list after the write. Only then may `DeletedMediaAssets` clean up the specific variant directory, the owner's legacy rendition pair or an eligible flat cover. It streams the surviving URLs, including franchise references. A shared path, malformed gallery, failed query or changed SQLite `data_version` during that scan prevents unsafe removal. Folder deletion rejects linked ancestors. Optional deletion skips a busy media lease to avoid carrying a stale decision across a backup or upload. Required writes and backups still wait for the lease.

Metadata refresh can replace a variant in the staged gallery before the caller writes the row. Retain the old variant files because the committed title or another owner may still need them. Displaced files can persist until whole-title cleanup and may be included in backups. Fixed-path main poster writes remain outside the transaction. The final reference check and unlink are separate operations.

### Card selection and basic statistics

A grouped page counts and orders logical cards before applying the offset. A matching member qualifies a confirmed franchise. Hydration includes its visible members across filters so member counts, status and other summaries describe the whole group. Unconfirmed franchises remain ordinary items. The no-confirmed-group path falls back to flat pages. The grouped reader binds selection, total and member and season reads to one deferred transaction. An out-of-range page can require its own count.

Cache entries use the media-list version captured before reading. Member pages share a filtered total across offsets. The grouped reader retains two independent logical order windows for up to ten minutes, one for 50-card requests (800 keys) and one for 500-card search-field requests (8,000 keys). Each slot includes the exact total and requires the same version, query and window start. Crossing an aligned boundary starts a window at the requested offset. A different filter or window replaces the earlier order in that slot. The [startup callback](PAGINATION_MEMORY_STARTUP.md#startup-experiment) preserves these orders and the connection pools. It hydrates only the requested page. Missing cached keys trigger selection again. Invalidate the version when list-visible data changes. Separate requests do not share a transaction.

Basic statistics aggregate logical status and completion counts in SQLite when confirmed groups count as one. Existing member order determines the representative type. Book eligibility honors promoted subcategories. Page, chapter, hour and episode progress retain their physical scopes. See the [query measurements and tradeoffs](LARGE_LIBRARY_PERFORMANCE.md).

## Test fixtures

Use `MediaFixtures.CreateDatabase` or explicitly initialize a fresh context. Insert franchises before members and parents before events, seasons, volumes and list memberships. `SeedMediaAsync` handles a title and its seasons or volumes. Read the stored result with the same repository operations used by the server. Keep foreign keys on and test invalid children by asserting rejection. Use synthetic temporary storage for [verification](TESTS_AND_AUDIT_GUIDE.md#verify-sqlite-ownership-and-paging).
