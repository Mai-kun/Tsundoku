# Library SQLite ownership

The server registers one scoped `AppDbContext` per unit of work. It owns and disposes its SQLite connection. Use `OpenConnectionAsync(ct)` when a command needs an open connection. Keep commands and readers local to their operation. Pass the caller's existing transaction through related writes. Never share a scoped connection between workers.

## Opening and initializing a library

- Every open, including a direct Dapper open or a reopen of a retained connection, checks `user_version` before applying connection settings. Unknown newer or negative versions fail closed. Keep the no-checkpoint protection for incompatible WAL files.
- Foreign keys, synchronous mode, busy timeout, page cache and memory mapping belong to each open. The context registers Unicode search and source matching functions. A repository operation uses the open connection without reapplying these settings.
- Application startup calls `EnsureSchemaAsync` before serving requests. WAL selection belongs to that library. Migration runs only when needed and stamps the supported revision after success. A repository read cannot bootstrap a missing schema.
- Staged restore uses its explicit initialization path without opting the staged file into WAL. Keep the backup journal, schema rejection, archive verification and restart recovery together. Search cache and offline database connections have separate lifetimes and settings.

## Writing and reading

Keep media, seasons, progress and history in their existing transactions. See [import reconciliation](JOBS_AND_IMPORT.md#import-ownership) and [settings ownership](SETTINGS_OWNERSHIP.md) for cross-store operations. Continue explicit deletion of dependent rows for historical libraries whose foreign keys may lack cascading actions. The Dapper.AOT module attribute and explicit value conversions remain required.

Flat library pages and totals share `AppendMediaFilters` for type, anime flags, status, promoted categories, Unicode search, linked sources and duplicate review. Keep ordering, limits and offsets on the row query only. A matching filter does not provide a snapshot across two statements if a writer commits between them.

## Test fixtures

Use `MediaFixtures.CreateDatabase` or explicitly initialize a fresh context. Insert franchises before members and parents before events, seasons, volumes and list memberships. `SeedMediaAsync` handles a title and its seasons or volumes. Read the stored result with the same repository operations used by the server. Keep foreign keys on and test invalid children by asserting rejection. Use synthetic temporary storage for [verification](TESTS_AND_AUDIT_GUIDE.md#verify-sqlite-ownership-and-paging).
