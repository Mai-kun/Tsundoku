# Background work and media import

## Job ownership

`JobManager` owns admission, state transitions, cancellation and subscriptions. A hosted worker consumes each lane. The worker creates a scope only for a job it has claimed and awaits disposal before settlement. After the empty-batch check, `BatchImportEnrichmentJob.RunAsync` supplies typed metadata dependencies to the matching routines. Conditional provider, priority and logging services are resolved on demand within that scope. Other queued callbacks retain their scoped provider. Neither queue nor progress survives process replacement.

```mermaid
stateDiagram-v2
    [*] --> Requested
    Requested --> Rejected : lane full or stopping
    Requested --> Queued : accepted ID
    Queued --> Running : lane worker claims job
    Queued --> Cancelled : remove before dispatch
    Running --> Completed : body and scope finish
    Running --> Failed : body or scope throws
    Running --> Cancelled : cancellation or shutdown
    Completed --> Expired
    Failed --> Expired
    Cancelled --> Expired
    Expired --> [*]
    Rejected --> [*]
```

| Decision | Contract |
|---|---|
| Admission | A manual lane isolates interactive work from normal tasks such as import enrichment. Each has one consumer and FIFO ordering. A busy manual lane cannot consume the normal lane's capacity or worker. |
| Bound | One pending subscriber budget of 64 distinct identities covers two active workers, two concurrent import progress records allowed by the HTTP limiter and 60 queued jobs. The split reserves 30 waiting slots per lane in addition to the running job. This is a count bound. A single batch can reference multiple titles. |
| Rejection | Direct scheduling receives HTTP 429 before a new identity enters the registry. Clients can retry after capacity returns. A duplicate unique request can return the existing active ID. An optional enrichment rejected after a successful media write leaves that write committed. |
| Cancellation | Remove queued work immediately and release its slot. Signal running work cooperatively. Keep the token source alive until the job and cancellation callbacks finish. Repeated cancellation cannot publish a second terminal state. Cancellation never rolls back an earlier committed import. |
| Completion | A reported completion is provisional until the body and its service scope have finished. Reject late checkpoints. On shutdown close admission, settle queued work and mark interrupted work cancelled. |
| History | Retain terminal states for at most five seconds or the latest 64 completions under load. Active states are independent of this limit. |

Direct refresh and enrichment requests return a syncing view on admission. The worker persists that state at execution. Import can already have committed syncing rows before optional enrichment. Its batch records the affected IDs for rejection and cancellation recovery. Recovery updates only rows still marked syncing, preserving unrelated fields and restoring pending review where applicable.

### Snapshot and SSE

Subscribe and capture the starting snapshot under the same lock as publication. Send the snapshot first. Each subscriber has at most one pending update per changed job. Workers never wait for network writes. Once 64 distinct pending IDs are exceeded the subscriber receives a fresh snapshot and the stream closes for reconnection. Clients reconcile against `GET /api/jobs`. A terminal transition replaces any pending progress for the same ID. A client disconnected longer than retention can observe absence instead of the terminal reason. There is no replay log.

The Flutter Activity Center rejects stale profile generations and earlier overlapping polls. It skips records changed by the stream during a snapshot request and refreshes the safety timeout for jobs that a fresh poll still sees as active.

## Import ownership

```mermaid
flowchart TD
    F[File or inline content] --> V[Validate and decode]
    V --> P[Provider parser]
    R[Remote profile] --> A[Provider acquisition]
    A --> P
    A -. requested SocialLib copy .-> D[Managed dump]
    P --> N[Normalize provider items]
    N --> B[Build preview with library index]
    B --> U[User selection]
    N -->|Direct import| M[Reconcile against current library]
    U --> M
    M --> T[Begin SQLite write and check data version]
    T -->|First conflict| M
    T -->|Second conflict| X[Reject and ask for retry]
    T -->|Stable| W[Persist media, children and lists]
    W -->|Failure or cancellation| Z[Rollback]
    W -->|Commit| I[Invalidate affected library and statistics projections]
    I --> E[Schedule enrichment and grouping]
```

| Stage | Owner and dependencies | Consistency boundary |
|---|---|---|
| Acquisition | `ImportInput` handles files and inline data. `SocialLibAcquisition` fetches and parses remote profiles for preview and direct import. | `ImportMediaHandler` owns the bounded client lifetime, credential lookup, optional dump and persistence. |
| Preview | `ImportMediaHandler` and `LibraryDuplicateDetector` | Preview IDs belong to one response. Preview reads the library and returns the selection model without committing media. |
| Reconciliation | Import handler and existing match rules | Rebuild the index from the current library. Preserve provider identity, exact and probable match rules, skipped items and selected custom folders. Keep costly matching outside the writer transaction. If an explicitly selected merge target has disappeared, refresh the preview. Never redirect that explicit selection to a heuristic match. |
| Persistence | `AppDbContext` and `AppSettingStore` using one connection | Compare SQLite `data_version` before matching and under the writer lock. Retry reconciliation once on a concurrent commit. Write parents, seasons, merged fields, list membership and any Steam identifier together. |
| Enrichment | `BatchImportEnrichmentJob` and the normal lane | Only schedule after commit. On rejection or cancellation release affected syncing flags without rewriting unrelated media fields. The worker can fail without invalidating the earlier commit. Recovery takes the SQLite writer before sampling ownership, then conditionally updates syncing rows outside the manager lock. Startup recovery can reconcile remaining syncing flags if cleanup fails. |
| Diagnostic copy | `SocialLibDumps` after successful preview or direct import | Its availability never decides whether media are committed. |

### Matching and completion

A preview or reconciliation attempt owns its own candidate snapshot. Load compatible categories, including shared book and manga provider identities and both anime storage types. Include explicitly selected and pre-skipped targets during reconciliation. Only the update path loads complete writable entities. Discard the snapshot and rebuild after a data-version conflict.

Seeded suggestions retain all potential partners in the seed categories, including unseeded bridges. Structural identities and marked title roots narrow the pairs passed to the existing evidence rules. The enrichment worker indexes sources when collision checking is needed. A merged-only batch can omit that snapshot.

The import handler advances the library version and invalidates advanced and taste statistics immediately after committing added or updated media. This covers explicit merges even when the row count stays the same. A rollback or import without media changes leaves these entries intact. The new list version covers search, filtered totals and grouped order windows. Basic statistics read SQLite directly. Advanced and taste entries use the generation of their shared cache when reading data. A result finishing after invalidation cannot satisfy a later request in the new generation. The fixed scope keys and five-minute expiry remain in place.

Enrichment can be delayed, rejected or cancelled after commit. Its later changes have their own invalidation. The running count tracks processed titles. The final 99% update precedes release of claims, suggestions and cache invalidation. The 100% summary follows that work on success. Use the job manager's terminal state for completion because subscribers can miss intermediate events. See the [stage measurements](LARGE_LIBRARY_PERFORMANCE.md).

### Input and diagnostic limits

Enforce 25 MiB on declared and actual uploaded bytes, decompressed MAL gzip bytes and UTF-8 inline content. Read compressed input through the bounded decoder. CSV caps field references and the header-by-row expansion at 25 MiB divided by eight. Import clients bound buffered provider responses to 25 MiB or a tighter existing limit. SocialLib folders share a site export budget. Limits apply per input and site. Parsed objects and indexes still require memory. Some synchronous document parsers observe cancellation only at stage boundaries.

A successful SocialLib profile import or requested preview can create a re-importable copy under `<data-dir>/imports/sociallib-v1/`. Only normalized bookmark fields are written. Raw provider responses, credentials, profile data, free-form notes and signed query strings are excluded. **Treat copies as private.** They can contain titles, progress, ratings and folder labels. A failed operation retains its error outcome without a raw input dump.

Use exclusive staging and rename. On publication or lookup, keep the newest seven managed copies for up to seven days based on last-write UTC, each at most 25 MiB. Remove abandoned staging files only in the managed namespace. Skip unknown names and reparse points. Legacy top-level files remain readable and are never pruned. An idle server does not run a timed sweep. A failed deletion is logged and retried on later access, so locked files can temporarily exceed the budget.

See the [verification guide](TESTS_AND_AUDIT_GUIDE.md#verify-jobs-and-import) for synthetic tests and published server probes.
