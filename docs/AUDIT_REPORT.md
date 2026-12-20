# Tsundoku engineering baseline | Phase 0

## Phase 8 · Packages B and C

[Library and tracking workflows](LIBRARY_WORKFLOWS.md) maps the 16 organization and tracking findings and the 23 interaction findings to their product behavior. The changes extend the existing API without a schema migration. Test manual membership separately from rule previews. Verify active-profile identity before switching and distinguish a queued operation from its terminal result.

The audit baseline was `0d710c84`. Keep the integrated gate, strict golden differences, published API probes and desktop smoke evidence separate. A test surface set to Android dimensions verifies layout and simulated Back handling only. Distribution qualification remains separate.

## Phase 8 · Package A

The [core workflow contracts](CORE_WORKFLOWS.md) map the 16 mandatory findings to user actions and persistence boundaries. The baseline at `0818398e` reproduced an unconfirmed search DELETE, a premature editor write and transmission of synthetic authorization headers to a changed origin. The database cases also reproduced rejected import candidates altering records, lost page and episode counts, and acceptance of an unusable storage target. These were isolated fixtures. The product audit did not establish incidents on user libraries.

## Phase 6 maintenance and reliability

17 December 2026. Base `634f1389`, verified integration `4edc7d8b`. [Replay guide](TESTS_AND_AUDIT_GUIDE.md#maintenance-verification) and external evidence at `H:/Projects/tsu-m634-01`.

- Eight failing cases showed that individual image deletion could lose files on rollback, remove shared assets or follow a linked parent. Two further reproductions showed cleanup waiting behind a backup lease and metadata staging unlinking a variant still named by a rolled-back row. [File ownership](SQLITE_PERSISTENCE.md#deletion-and-files) now separates required writes and optional cleanup. The focused set passed 90 tests. A late new reference can still race an unlink.
- [Import and jobs](JOBS_AND_IMPORT.md) separate SocialLib acquisition from persistence and bind typed dependencies for batch matching. Worker scope ownership and admission remain unchanged. Flutter accepts a legacy string `error` when `detail` and `title` are absent. Existing validation priority and server responses remain intact.
- A native test reproduced unsafe `WM_FONTCHANGE` before controller creation. The runner guards dispatch and destroys the controller before COM shutdown. Managed Windows shutdown requests a flush before the bounded child fallback. Tray exit no longer forces server exit after 150 ms. A blocked client can still miss a final write. The original Windows system dialog remains unexplained.
- The [release workflow](PRODUCTION_READINESS.md#trust-and-deployment) accepted RSA-2048 and EC keys incompatible with the updater. Six local tests now cover key compatibility, package signatures and publication checks. No production trust anchor or hosted enforcement was tested.

Windows Release on a private desktop, three 10k runs per series. The Flutter tree built at `8ef801f1` matches the integrated tree. Counts include aborted requests. Historical numbers are from [Phase 5.5](STABILITY.md).

| Window and workload | 5.5 pages, median [range] | Maintenance pages, median [range] |
|---|---|---|
| Direct hide, completion | 62 [60–62] | 36 [36–36] |
| Direct hide, cancellation | 51 [51–52] | 37 [37–37] |
| Minimize, completion | 36 [36–36] | 36 [36–36] |
| Minimize, cancellation | 37 [37–37] | 37 [37–37] |

The runner reconciles visibility of the host and embedded view. Each trial restored both states, received job events and stopped both processes via the API with exit 0. A separate tray attempt could not create the notification icon on the isolated desktop. Physical interaction remains unverified.

Windows and WSL2 Linux x64 NativeAOT each matched 89 HTTP expectations, including four trigger-induced 500 responses. Each passed eight SQLite integrity and foreign-key checks and two shutdowns. Serilog IL2104 and FluentValidation IL3053 remain visible. The JIT reflection suppression is local to one method.

**Integrated gate passed 20/20.** Backend 1,038 passed, two Linux-only skips. Flutter analysis clean. Raw Flutter exit 1 comprised 1,536 passes, one skip and the three existing exceptions `media_detail_view`, `09_settings_import`, `10_media_detail_view`. All 12 comparison images matched Phase 6.1. Keep exceptions pending visual approval. Twelve architecture guards and 56 Python tests passed. Separate NuGet and Pub advisory checks and secret heuristics passed. No dependency change.

Retain the deterministic gate for routine changes. Use targeted Release qualification for affected paths. Keep hosted signing and recovery, Docker runtime, Android devices, native Linux graphics and the Windows tray on the release checklist. Defer xUnit migration until discovery, platform skips and coverage can be compared. Retain the Android plugin compatibility bridges and legacy installer fallbacks.

## Phase 6.1 data integrity and cache consistency

On `2e4034b8`, aborting a single parent deletion left the TV parent without its season, event, list membership, cover or attachment. Category reset already rolled back as a unit. Both paths could remove shared files and leave non-FK franchise references. Commit `a53579cb` makes the database deletion atomic, retires affected pending proposals and clears stale preferred members. Files are checked after commit. See [SQLite ownership](SQLITE_PERSISTENCE.md#deletion-and-files) for remaining filesystem races.

With warm caches a non-Steam import left one card visible instead of two or three. A concurrent calculation could also republish statistics for a deleted title. Commits `0b8483fe` and `ec72543e` protect publication and [invalidate committed changes](JOBS_AND_IMPORT.md#import-ownership) before enrichment. A separate WAL test returned one search row with a zero total on both flat paths. Commit `6bf081f0` binds cold page, TV seasons and count to a short read transaction. Filtered counts and grouped windows retain versioned reuse. No schema, API or Flutter changes.

Windows and WSL2 Linux x64 NativeAOT probes on `6bf081f0` each matched 63 expected HTTP results, including two deliberately aborted deletes, two successful shutdowns and six SQLite checks with no foreign-key violations. A separate in-memory SQLite probe of the added asset reference query took a median 2.10 ms at 1k and 24.26 ms at 10k surviving titles, three trials each after warm-up. It includes Python row iteration and excludes filesystem work. No end-to-end speed claim follows.

The single integrated gate on `f45e2420` passed 19 of 20 stages. The sole failure was whitespace in one test initializer. After `fa583f98`, the same full `dotnet format --verify-no-changes` command passed independently. The initial gate remains recorded as failed. Backend results were 1,018 passed and two Linux-only skips. Flutter analysis passed. Raw Flutter exit 1 comprised 1,534 passes, one skip and the three policy exceptions `media_detail_view`, `09_settings_import` and `10_media_detail_view`. All 12 comparison images matched Phase 5.5. [Replay instructions](TESTS_AND_AUDIT_GUIDE.md#phase-61-data-integrity) and external logs at `H:/Projects/tsu61-2e40-01`.

The two Phase 5 maintenance risks concerning deletion and immediate import visibility are addressed within these boundaries. Track cleanup after interrupted filesystem operations and visibility across concurrent HTTP requests separately if reproducible issues arise. Prior edits to a merge target have a separate commit boundary. The historical Windows error and desktop qualification remain independent.

The [Phase 5.5 stability report](STABILITY.md) records the director query correction, reduced reloads while minimized and removal of expired prefetch references. The 59-minute Windows and 30-minute WSL2 server runs completed without crashes or SQLite failures. Direct Win32 hide still allowed redundant reads. All 20 gate checks passed under the existing golden policy. Three historical Flutter differences matched Phase 5.4. The earlier intermittent Windows error remains unresolved.

The [Phase 5.4 idle resource review](IDLE_RUNTIME.md) records the empty refresh check, authenticated stream leases, job expiry and Flutter reconciliation. Three 10k trials reduced process reads from 11,481,088 to 4,096 bytes during the first scheduled check. Median combined Home CPU time was unchanged. The integrated gate passed under the existing golden policy. All three known differences matched Phase 5.3. The pre-existing director summary error, shell tray click and native Linux display remain open.

The [Phase 5.3 Flutter review](FLUTTER_RENDERING.md) covers virtualized card reuse, job animation lifetime and targeted image invalidation. The integrated gate passed under the existing golden policy. Three historical differences remain byte-identical to Phase 5.2. The Windows Release idle CPU reduction was reproducible. Display presentation and GPU speed remain unverified.

The [Phase 5.2 performance review](PAGINATION_MEMORY_STARTUP.md) covers the bounded grouped-page order cache, per-request Dio cancellation and startup memory behavior. The integrated gate passed. Strict golden verification still reports three known differences, all byte-identical to the previous run. Linux separately passed both AppImage tests skipped on Windows.

For the subsequent [Phase 5.1 large-library comparison](LARGE_LIBRARY_PERFORMANCE.md), see the paired Windows and Linux NativeAOT results, Flutter measurements, import timings and known regressions. The Phase 0 record below remains historical.

Recorded on 12 December 2026 (Europe/Moscow) from Tsundoku **0.9.0**, base commit `4a458428504ca095bd5e2853e0c075562047e704` on `dev`. Before runs used the committed source. After runs applied the Phase 0 engineering and test changes in detached verification worktrees. Pre-existing unrelated edits in the primary worktree were outside this baseline. The Windows package used a second, short-path checkout. All server runs used disposable fixtures and loopback. No production profile or `Databases/` directory was accessed.

**Host** Windows 11 Pro x64, build 26300, AMD Ryzen 5 2600 with 12 logical processors, 15.93 GiB RAM. .NET SDK 10.0.404, runtime 10.0.15, MSBuild 18.9.15, Flutter 3.50.1, Dart 3.14.0, Task 3.54.0. Platform versions describe this execution host. See the [runbook](TESTS_AND_AUDIT_GUIDE.md) for reproduction and raw evidence locations.

## Infrastructure inspected

- All engineering utilities under [scripts](../scripts), including release-note tests, schema and coverage tooling, SQLite utilities, screenshot tooling, audit orchestration, security, smoke checks, resource measurements, profiles, and benchmarks. Read [Taskfile.yml](../Taskfile.yml), [build.sh](../build.sh), the [localization hook](../.githooks/pre-commit), the [release workflow](../.github/workflows/release.yml), and the previous audit reports.
- Backend xUnit test and fixture setup, Coverlet, BenchmarkDotNet, Flutter unit/widget and golden tests, source architecture guards, optional documentation screenshot harness, and compiler and analyzer configuration. The backend is .NET NativeAOT with Dapper and SQLite. The Windows client is Flutter desktop. The server project cleanup removed an overridden AOT option and a retired web directory exclusion. The release workflow packages the artifacts and runs the artifact smoke script.
- Reviewed normal tests for assertion and boundary quality, skips, timers, environment coupling, external-service calls, and instrumentation exclusions. This was an infrastructure and targeted source audit. The test corpus was executed, and individual assertion quality findings below come from the inspected cases.

## Verification

| Check | Before | Phase 0 result |
| --- | --- | --- |
| Release server build | Pass, 0 reported warnings | Pass in the Windows package pipeline before OpenAPI export, 0 reported warnings under existing project settings. |
| Backend xUnit and coverage | 698 passed / 76 failed with inherited `ASPNETCORE_URLS=http://127.0.0.1:0`. The Release coverage artifact contained zero instrumented lines. | Debug xUnit **774 passed / 0 failed / 0 skipped**. Coverlet **60.0% lines (27,703 / 46,137)** across 279 instrumented product files, **56.2% branches (14,907 / 26,548)** from collector totals. Release xUnit also passed **774 / 0 / 0** without coverage. |
| Flutter static analysis | Pass, no issues | Pass, no issues. Audit Dart scripts also passed static analysis. |
| Flutter suite and coverage | **1,428 passed / 12 failed**. Failures were nine golden comparisons, two locale-parity assertions and the stale MediaList fixture. | Full coverage run **1,428 passed / 10 failed / 1 skipped**, including the nine unchanged golden differences and the intermediate MediaList fixture. The final fixture passed in its separate targeted rerun. LCOV **80.53% lines (40,256 / 49,988)** across 242 instrumented app files, with no branch/function instrumentation. |
| Flutter architecture and localization | Locale source parity falsely failed on two intentional source shapes. The runtime parity test duplicated the structural check. | Architecture suite **12 passed**. Full-source localization CLI passed. The separate targeted CLDR, locale switching and round-trip model run **passed 35 tests** after filling four missing fields in the synthetic MediaList fixture. Exact JSON equality remains asserted. |
| NativeAOT and Windows package | First long-path checkout failed in the Windows Flutter plugin linker before NativeAOT was reached. | Windows Release Flutter and `win-x64` NativeAOT publish **passed** via `build.sh` from the short-path checkout. The standalone `task openapi` also passed on Windows and emitted 125 paths and 125 schemas. Linux remains unverified. |
| Artifact smoke, forced boot failure | Process failed to start, smoke returned **0** | Same failing executable returned **1**. The built Windows artifact **passed** all four API probes, checks for Flutter executable/AOT snapshot and OpenAPI, clean boot log, and HTTP shutdown with exit 0. |
| Security scan | Exit **0** with an unchecked NuGet parse and retired npm reporting | NuGet scan completed, zero advisories in the returned direct/transitive results across four solution projects. Flutter drift was informational, 17 of 37 listed dependencies outdated. The heuristic found zero matches in 974 scanned source files. |
| Python tooling regressions | Release-note tests ran, no audit error-path regression suite | **6 release-note tests and 5 audit-tooling tests passed**. Smoke, absent benchmark results, LCOV unavailable metrics, and read-only SQLite checks exercised. |
| Documentation screenshots | The normal suite counted a placeholder as a pass. A live run then stopped at image 13 on retired Settings navigation. | Synthetic demo seed passed. With current navigation the run reached all 31 captures, then exited nonzero after header and teardown assertions. No documentation images were replaced. |
| Server self-check and SQLite utilities | No trustworthy aggregate in the old report | Server CLI self-check passed. SQLite health succeeded against the generated API fixture. Genre extraction resolved two sample tags and reported two unknown tags against the bundled JSONC dictionary. |
| Format and source scans | Ad hoc format/fix orchestration could mutate the checkout | Dart format verification and `dotnet format --verify-no-changes` returned nonzero with existing formatting drift. Neither was used to rewrite the app. Dart scripts analyzed separately. Source and animation heuristics completed as advisory scans. |

The nine goldens had the same pixel differences before and after the tooling changes. Names and differing pixels are `app_scaffold_placeholder` (5.00%), `detail_sidebar` (0.04%), `media_detail_view` (2.23%), `00_home_view` (16.18%), `01_category_view` (6.56%), `07_settings_sources` (12.30%), `08_settings_search` (24.06%), `09_settings_import` (7.48%), and `10_media_detail_view` (2.01%). The final MediaList test correction passed in the targeted rerun. The configured documentation screenshot run reported its own failure separately. A third full Flutter run was not repeated for the fixture changes.

The focused Release xUnit host probe passed without a listening URL and failed with the inherited ephemeral URL, reproducing the before-run host setup defect. The audit runner removes that specific inherited setting for xUnit. Backend coverage uses Debug PDBs and reports instrumented lines. There is no percentage for uninstrumented source, native code, generated code, or nonproduct assemblies.

#### Test infrastructure findings

- The Flutter 5,000-item widget check replaces the API adapter and jobs transport. Its request-count and cache assertions cover client behavior. Its stopwatch includes test harness and fixture work and cannot establish release frame timings, network latency or combined system resource use.
- Backend integration tests exercise real SQLite and server endpoints. The live AniList preview depends on upstream availability and data. Cache expiry and settings watcher tests depend on host timing. Tests that assert exact transport/request counts can catch a boundary regression. They give no evidence about a provider's live response.
- Flutter goldens use a widget-test rasterizer and platform-local environment. Exact pixel differences are observable, and their cause can be a UI change or environmental baseline drift. The live screenshot fixture separately exercised actual HTTP data and exposed a duplicate `idle` key in the header `AnimatedSwitcher`, a related layout overflow, and focus/build-scope assertions during test teardown.

## Warnings and suppressions

- A Release warning probe restored `IL2026`, `IL3050`, and `IL2104` visibility while retaining the other project exclusions. It emitted **12 actual warnings**: IL2026 and IL3050 at six reflection-based JSON call sites. Sites are `MediaMetadataApplier` (serialize and deserialize), `AnimeOfflineDatabaseImporter`, `ImdbBasicsImporter`, `OfflineDatabaseManager`, and `OpenVgdbImporter`. No new suppression was added. A successful publish or startup smoke exercises only the code reached in those runs.
- Existing policy in [.editorconfig](../.editorconfig) suppresses several whole analyzer categories and all analyzer diagnostics in its test scope. The server project suppresses the three AOT codes above, NETSDK1194, CA1707 and CA1720. The backend test project also suppresses three nullable-warning codes. Flutter extends `flutter_lints` and excludes build and platform directories. Analyzer results are limited to that configuration.
- Windows Flutter dependencies emitted CMake CMP0175 developer warnings for plugin custom commands. The first long-path package attempt also emitted a Windows temporary-path warning and failed with linker LNK1104. This run cannot establish the Windows DPI or other desktop rendering behavior from the package or headless tests.

## Measurement evidence

These observations were taken on the shared Windows host. Build and test activity overlapped some samples. The measurements provide reproducible workload definitions and one observed snapshot. There was no paired before-and-after performance experiment.

| Workload | Observed result and scope |
| --- | --- |
| Fresh process, empty fixture | **8,554 ms** from launch to first successful HTTP response, Windows Release CoreCLR. OS cache state was unmeasured. |
| Server memory | After 4 s idle, **50.1 MiB** working set / **21.6 MiB** private committed. Seven samples during the 500-row workload ranged **98.5–112.7 MiB** working set / **39.4–54.7 MiB** private committed. **3,476** successful requests, **0** failed. Two seconds after explicit trim, **11.8 MiB** working set / **28.0 MiB** private committed. The trim endpoint's managed estimate was **7.2 → 3.7 MiB**. |
| API response sizes | 500 records, seven routes, one warmup and three timed samples per route. Across the sampled responses: **1,115,992 B** identity, **79,131 B** offline gzip, **294,702 B** actual Brotli. `/api/media` measured **874,663 B** identity, **39,522 B** offline gzip, **234,420 B** actual Brotli. Gzip is an offline encoding, and no response headers or network framing are included. |
| API latency and budgets | Cross-route mean of medians **55.6 ms** on the exact-byte run. `/api/media/calendar` median **127.135 ms** against the existing **100 ms** budget. The script reported failure. An earlier corrected-fixture run measured **25.079 ms** on the same route during a different overlap of other work. Record the budget miss and repeat under a quiet host before inferring a regression. |
| EventPipe server profile | Release CoreCLR, 500 seeded records, **127/127** HTTP successes in **5.346 s** during capture. Success latency mean **334.85 ms**, p50 **217.66 ms**, p95 **976.41 ms**, p99 **1,778.89 ms**. Raw counters and Speedscope trace retained. This is a concurrent diagnostic workload with instrumentation overhead. |
| SQLite fixture integrity | Generated 500-row API fixture, 171 × 4,096-byte pages, **684 KiB**, zero free pages and zero WAL bytes at inspection after orderly shutdown. `PRAGMA integrity_check` returned `ok`. |
| NativeAOT server memory | **4,953 ms** fresh process to first successful HTTP response. Idle **1.7 MiB** working set / **30.3 MiB** private committed. Active samples **47.2–54.0 MiB** working set / **46.0–53.1 MiB** private committed, **5,585** successful requests and **0** failed. After explicit trim **5.1 MiB** working set / **32.7 MiB** private committed. Managed estimate **9.7 → 5.8 MiB**. This was a separate run under different host conditions. |
| BenchmarkDotNet | Initial generated project build exceeded the 120 s default before producing samples. Short-path checkout and a 600 s build timeout allowed all seven Release CoreCLR `ShortRun` benchmarks to execute. The generated build took 162 s. All existing latency and allocation budgets passed. |
| Stress workload | 500 records on Release CoreCLR, 50/50 synthetic cover requests succeeded, and SQLite integrity passed. Fixed pagination offsets can include empty pages. Second run p95 values rounded to **2 ms** for burst list, **2 ms** for search, **15 ms** for advanced stats and **5 ms** across 40 fixed pagination offsets. The first run under concurrent work measured 210, 394, 210 and 95 ms respectively. The timings are an API workload. |

BenchmarkDotNet reported these means per operation and managed allocation sizes. The raw export preserves all sampled statistics and GC collections per 1,000 operations.

| Method | Mean | Allocated/op |
| --- | ---: | ---: |
| `CalculateAdvancedStats` | 87.61 μs | 4.41 KiB |
| `CalculateTasteProfile` | 79.53 μs | 1.73 KiB |
| `EvaluateSmartList` | 120.41 μs | 16.23 KiB |
| `EvaluateCandidates` | 72.39 μs | 24.34 KiB |
| `NormalizeGenres` | 9.17 μs | 1.85 KiB |
| `ParseMangalibJson` | 914.63 μs | 227.49 KiB |
| `ReadAnyRecordsCsv` | 42.62 μs | 62.62 KiB |

The Windows memory samples exclude the Flutter process, GPU, and whole-system footprint. Private committed memory and resident working set are separate quantities. Warm relaunch against an existing fixture, OS-cache-controlled cold start, managed heap snapshots, end-to-end UI frame timing and combined client/server memory remain unmeasured. No historical performance figure was carried forward as a measurement.

## Confirmed tooling defects and corrections

| Root cause | Applied correction |
| --- | --- |
| Audit orchestration reused cached success, duplicated gates, ran auto-fixes, and rendered retired architecture as current. | [Audit runner](../scripts/audit_runner.dart) and [report generator](../scripts/generate_audit_report.dart) emit a fresh manifest with per-step logs, actual exit codes, and skip reasons. [Taskfile](../Taskfile.yml) separates audit, check, fix, profiling, and benchmarks. Removed the historical generated HTML. |
| Smoke recorded failure in memory, then returned before setting a nonzero process exit. Its frontend check accepted obsolete web layouts. | [Artifact smoke](../scripts/smoke_test_artifact.dart) sets failure immediately and checks bundled Flutter desktop files, parsed OpenAPI and server lifecycle. [build.sh](../build.sh) now propagates failed native-library staging on Linux. |
| Security swallowed scanner and parse errors. Pub drift was presented beside obsolete npm security output without a clear distinction. | [Security audit](../scripts/security_audit.dart) validates NuGet results and scanner failures, keeps Flutter drift informational, and reports filtered secret-scan scope without secret values. |
| Development tooling could discover a user's existing database, some measurements used shared mutable fixture paths, and SQLite checks reported statistics they had never queried. | [Seeder](../scripts/seed_dev_db.dart), [screenshot capture](../scripts/capture_docs_screenshots.dart), [SQLite health](../scripts/inspect_sqlite_health.dart), [genre extraction](../scripts/extract_offline_genres.dart), and [benchmark seeding](../MediaTracker.Benchmarks/Program.cs) use disposable or explicit synthetic fixtures. SQLite inspection opens read-only and reports freelist ratio. The offline genre reader now uses the current JSONC taxonomy, provider maps and aliases. Its historical flat-dictionary parser failed on the bundled file. |
| Profiling fabricated missing measurements, stress conflated API timing with UX, and aggregation conflated latency and memory kinds. | [Memory](../scripts/measure_memory.dart), [payload](../scripts/measure_api_payloads.dart), [profile](../scripts/profile_backend.dart), [stress](../scripts/stress_test.dart), and [benchmark runner](../scripts/run_benchmarks.dart) report observed units and workload scope and reject unsuccessful or empty measurements. |
| Coverage summaries accepted empty instrumentation or described unavailable LCOV metrics as measured. Locale parity was duplicated and used literal source-shape equality. | [Coverlet settings](../MediaTracker.Tests/coverlet.runsettings) and [backend](../scripts/parse_backend_coverage.dart) and [Flutter](../scripts/parse_frontend_coverage.dart) parsers report instrumented scope explicitly. The [architecture suite](../tsundoku-flutter/test/architecture) owns translation key parity. The [screenshot harness](../tsundoku-flutter/test/screenshots/docs_screenshots_test.dart) reports an explicit skip without fixture configuration. |
| Source heuristics included EF rules, blind source rewrites, and arbitrary animation scores. | [Code heuristics](../scripts/inspect_code_smells.dart) and [animation heuristics](../scripts/audit_animations.dart) are read-only and advisory. The optional [image review](../scripts/ai_ui_review.dart) requires an explicit synthetic directory and no longer starts a parallel capture pipeline. |

## Findings and execution order at the Phase 0 baseline

| Priority | Finding | Follow-up |
| --- | --- | --- |
| P0 | No confirmed application-critical defect in the checks executed. | Preserve explicit fixture isolation and the smoke failure regression as gates. |
| P1 | Six JSON call sites hide trim and dynamic-code diagnostics under the project's existing AOT suppression. | Verify each affected serialization path under a published NativeAOT process, beginning with metadata persistence and offline import. Then remove blanket suppressions incrementally. |
| P1 | Live documentation capture reproduced duplicate header keys and a related overflow. Focus/build-scope assertions also occurred during teardown. | Reproduce the header transition with a focused widget test and determine whether the teardown assertions persist after the header issue is corrected. |
| P1 | Nine Windows Flutter golden differences remain. | Triage the failing images against the intended UI and pinned rasterization environment. Keep existing expectations until each difference is reviewed. |
| P2 | The backend suite contains a live AniList import preview. Expiry tests use real delays, settings rely on filesystem watcher delivery, and integration fixtures set process-wide environment variables. Provider stubs test our boundary behavior only. | Make the tests' timing and configuration deterministic and keep a separately visible, opt-in live-provider contract check. `Category=LiveExternal` identifies the known AniList test and the full baseline continues to run it. |
| P2 | The Calendar request exceeded its latency budget once on a contended host. | Repeat across a quiet host and equivalent fixture sizes before profiling or changing application behavior. |
| P2 | Flutter package drift is measured. Flutter vulnerability coverage and repository-history secret scans are outside the current security check. | Add a supported vulnerability source and review dependency drift before relying on the scan for release risk. |
| P3 | Source formatting drifts from current SDK formatters. CPU, allocation, and memory baselines are platform and workload-specific. | Record formatter/toolchain versions in a dedicated change, then measure client-side and combined resources if they are needed for later work. |

Suggested order is AOT runtime coverage, header and golden triage, test determinism, quiet-host measurement and dependency coverage, then formatting and broader resource baselines. Changes in this phase stop at engineering infrastructure, test infrastructure and documentation.

## Evidence and incomplete checks

The retained evidence roots are `%TEMP%/Tsundoku-Phase0-f8b2381c/reports` and `H:/Projects/tsu-audit-f8b2/reports` on the execution host. The `phase-0-index` subdirectory of the first evidence root contains a generated report with linked check logs. The roots also contain TRX/Cobertura, LCOV, JSON measurements, and trace files. This repo keeps the findings and methods in Git while leaving raw generated evidence in the isolated checkout. The checks were run individually in isolated Windows worktrees. The Task entry point was verified with a dry run, the runner CLI rejected an invalid argument with exit 2, and the report generator was exercised against the recorded evidence. Linux packaging and smoke, desktop end-to-end rendering, and externally hosted release workflows require separate runs. Gemini review was outside this run because it transfers screenshots to an external service.

## Phase 0.1 closure

Verified against `dev` at `4a458428504ca095bd5e2853e0c075562047e704` with the Phase 0 and 0.1 changes applied in the isolated Windows checkout. Unrelated working-tree drafts were outside this verification snapshot. Raw evidence is under `H:/Projects/tsu-audit-f8b2/reports/phase-0.1` and the audit invocation's `reports/baseline-*` directory. Host and SDK versions match the Phase 0 environment above.

### NativeAOT diagnostic disposition

Every row below had **IL2026** because the overload is annotated `RequiresUnreferencedCode`, and **IL3050** because it is annotated `RequiresDynamicCode`. App-provided generated resolver configuration does not alter those overload annotations. The alternative-title and extra-data writers already intended to use generated metadata and preserve literal Unicode. All six now supply a generated `JsonTypeInfo` directly. The shared searchable-storage context retains relaxed escaping for SQLite text searches. The reader uses the default generated context and accepts existing stored JSON.

| Call site and former overload | Warnings | Disposition and published artifact proof |
| --- | --- | --- |
| [MediaMetadataApplier.SerializeAltTitles](../MediaTracker.Server/Domain/Rules/MediaMetadataApplier.cs), `Serialize<IReadOnlyList<string>>(value, options)` | IL2026, IL3050 | `SearchableStorage.IReadOnlyListString`. Native POST created the item, and SQLite stored its literal Cyrillic and CJK title. |
| [MediaMetadataApplier.DeserializeAltTitles](../MediaTracker.Server/Domain/Rules/MediaMetadataApplier.cs), `Deserialize<List<string>>(json, options)` | IL2026, IL3050 | `Default.ListString`. Native detail GET returned the same title from the persisted row. |
| [AnimeOfflineDatabaseImporter](../MediaTracker.Server/Infrastructure/ExternalApis/Offline/AnimeOfflineDatabaseImporter.cs), `Serialize<OfflineExtraData>(value, options)` | IL2026, IL3050 | `SearchableStorage.OfflineExtraData`. The real importer produced a SQLite row with the literal synthetic Cyrillic synonym. |
| [ImdbBasicsImporter](../MediaTracker.Server/Infrastructure/ExternalApis/Offline/ImdbBasicsImporter.cs), same serializer overload | IL2026, IL3050 | Same generated type info. The native importer persisted the synthetic IMDb ID and numeric runtime from TSV. |
| [OfflineDatabaseManager.MergeTagsIntoExtraData](../MediaTracker.Server/Infrastructure/ExternalApis/Offline/OfflineDatabaseManager.cs), same serializer overload | IL2026, IL3050 | Same generated type info. The native cleanup moved an unknown tag into extra data and preserved the existing Cyrillic synonym. |
| [OpenVgdbImporter](../MediaTracker.Server/Infrastructure/ExternalApis/Offline/OpenVgdbImporter.cs), same serializer overload | IL2026, IL3050 | Same generated type info. The native importer wrote literal Cyrillic developer metadata from the synthetic OpenVGDB SQLite source. |

Removed the global IL2026, IL3050, and IL2104 suppressions from the server project. The final `win-x64` publish completed with the twelve application warnings gone. It exposed four dependency warnings that remain visible: IL2104 from Dapper 2.1.66 and Serilog 4.3.0, and IL3053 from Dapper 2.1.66 and FluentValidation 12.1.1. The published Windows binary passed the [native storage probe](../scripts/verify_native_storage.py) and shut down with exit 0. The dependency warnings apply beyond the paths covered here and remain on the backlog.

### Golden dispositions

Compared the master, actual, and isolated pixel diff for every failure. The percentages below are Phase 0 differences against the old images. Replaced only these nine references using their captured actual images and verified them through the current Flutter suite. No tolerance or comparison settings changed.

| Golden | Prior diff | Classification and repository evidence |
| --- | ---: | --- |
| `app_scaffold_placeholder` | 5.00% | Intended. Toolbar square row-limit control (`7e5df570`), search shortcut and copy (`14334ba7`, `22d6de66`), and completion-date sort copy (`3cf03839`). Toolbar height shifts the empty-state panel. |
| `00_home_view` | 16.18% | Intended. The toolbar changes move the grid up 12 px. All 1,600 sampled poster pixels matched after alignment. The baseline already included the scrim from `3c8122a4`. |
| `01_category_view` | 6.56% | Intended. The same 12 px shift appears in the single-category fixture, with all 1,600 sampled poster pixels matching after alignment. |
| `07_settings_sources` | 12.30% | Intended. Settings header bounds and position (`b8dbe361`) and the Sources subtab's search naming and layout changes (`14334ba7`, `ad2e45d6`). |
| `08_settings_search` | 24.06% | Intended. Alias editing and its compact layout (`14334ba7`, `ad2e45d6`), plus the automatic external-search setting (`22d6de66`). |
| `09_settings_import` | 7.48% | Intended. Shared Settings header correction (`b8dbe361`) moves the existing Import content. Controls and selection are the same in both images. |
| `detail_sidebar` | 0.04% | Intended. The entire changed rectangle is the auto-update chevron introduced as an interactive control in `19a26f68`. |
| `media_detail_view` | 2.23% | Intended. Synopsis padding and metadata pair order (`f252cacc`) and interactive auto-update (`19a26f68`). |
| `10_media_detail_view` | 2.01% | Intended. Same synopsis and metadata changes, plus the default auto-update row above voice settings (`19a26f68`). |

The live capture failure was a genuine application regression outside those nine image differences. The header's default `AnimatedSwitcher` transition keys derived from repeated state keys. When a request returned to idle before the outgoing fade finished, the transitions could collide and corrupt the widget tree. The header now lets the switcher assign each fade its own identity, with the original duration and curves. The new widget test fails with duplicate keys against the old header and reproduces fast activity alternation. The same live capture completed all 31 views after the header fix, including teardown. The final capture also verifies HTTP shutdown and exit 0 before copying staged images. The title search scene checks the local fixture result without requesting an external search. Documentation assets in Git were preserved.

### Verification and advisory coverage

- The actual [audit orchestration](../scripts/audit_runner.dart) ran from the isolated checkout. The deterministic backend suite collects coverage, and the separately reported `LiveExternal` AniList test still runs as an independent gate. The search cache expiry tests now insert already-expired entries using the existing TTL parameter, avoiding real-time sleeps.
- The [security tool](../scripts/security_audit.dart) queried OSV for **148 exact public Pub package versions** from the lockfile. Zero matched known advisories. Five Flutter SDK entries were outside the Pub feed. Zero matches includes packages without a published record. It does not cover the Flutter SDK, native/plugin binaries, advisory publication delays, or private package sources. Dependency drift is reported independently, with 17 upgradable versions among 37 listed dependencies in the measured run. [OSV batch API](https://google.github.io/osv.dev/post-v1-querybatch/), [OSV data sources](https://google.github.io/osv.dev/data/), [Pub advisory documentation](https://dart.dev/tools/pub/security-advisories)

The first real audit invocation exposed a reusable Flutter test-asset cache problem. It loaded a Vulkan `material_ui` shader into the software renderer and failed 15 interaction tests. The pinned Flutter SDK's test asset cache checks the manifest, inputs and flavor, without keying the bundle by renderer. The runner now invalidates only the generated unit-test asset manifest and selects the software renderer explicitly. It also decodes child logs as UTF-8 so source and test messages remain readable on Windows. The nine approved goldens already matched in the diagnostic invocation.

The Phase 0 statement that the full-source localization CLI passed does not hold for the audited snapshot. The actual command reports 44 existing Cyrillic comments flagged by source policy in `home_view.dart` and `background_jobs_modal.dart`. The localization architecture widgets passed separately. The source guard and its checking scope were preserved.

| Final verification | Result |
| --- | --- |
| Release server build and analyzers | Release CoreCLR build passed without compiler warnings. Flutter and engineering Dart analysis passed. Published NativeAOT completed with the four visible dependency warnings listed above. |
| Backend test gates | **773 deterministic tests passed**. The separately reported live AniList contract passed **1/1**. Isolated deterministic Coverlet results were **59.6% lines (27,482 / 46,123)** and **55.7% branches (14,798 / 26,548)**. This instrumented run excludes the independently executed live test, so its counts are not directly comparable to the Phase 0 combined collector. |
| Final Flutter suite | **1,439 passed / 0 failed / 1 skipped**, including all nine refreshed goldens and the header regression. The skip is the opt-in documentation capture without a fixture URL. The separate configured capture passed all 31 images, including HTTP 204 shutdown and exit 0. |
| Final Flutter coverage | **80.53% line coverage (40,258 / 49,990)** across 242 instrumented app files from this full run. Branch and function coverage were unavailable. |
| Actual `task audit` | **15 passed, 4 failed, 1 not run** in the final execution. The Dart runner returned **1** and Task mapped the failed child to process exit **201**. It continued after the Dart formatter, 44-comment localization guard, and .NET formatter failures. The security component also reported its unavailable NuGet and Pub drift lookups. OSV Pub and source scan passed inside that same component. [Run manifest](H:/Projects/tsu-audit-f8b2/reports/baseline-96748245/results.json) |
| Verification scope | Windows only. The standalone NativeAOT build and application storage proof were run. The integrated `task audit -- --full` also repeats packaging, stress, benchmarking, and profiling from Phase 0 and was left unexecuted in this closure. Linux and hosted workflow results remain unverified. |

After the final audit, the same standalone security tool and both underlying package commands returned zero. NuGet reported zero advisories across four projects, while Pub drift reported 17 upgradable versions. The audit logs did not retain the child diagnostics needed to explain the earlier exit codes. The successful follow-up is separate evidence and leaves the original audit result red. [Security follow-up](H:/Projects/tsu-audit-f8b2/reports/phase-0.1/security-followup.json)

No backend or Flutter test process from the runs was left running. The NativeAOT and Calendar tools removed their temporary fixture directories. The 31 staged screenshots and the explicitly requested synthetic documentation fixture were retained with the raw evidence. [Screenshot capture log](H:/Projects/tsu-audit-f8b2/reports/phase-0.1/docs-final.log)

### Calendar performance

The [payload tool](../scripts/measure_api_payloads.dart) now supports a Calendar-only run through `task api-payloads -- --calendar --server=…`. Each Release process received a fresh 500-title fixture. Within each pair, the fixture used the same UTC date, size and seeding algorithm. Each of three rounds used five unmeasured warmup requests and 30 sequential identity responses. The unchanged 100 ms median gate applies to every round. The aggregate statistics below use 90 requests per run and nearest-rank tail percentiles. Times include the loopback HTTP request and full response read.

| Sample | Release runtime | Round medians, ms | P50, ms | P95, ms | P99, ms | Identity bytes |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| Dec 11 UTC | CoreCLR | 30.001, 27.553, 27.895 | 28.423 | 34.544 | 40.214 | 69,801 |
| Dec 11 UTC | NativeAOT | 13.050, 13.255, 14.494 | 13.626 | 17.151 | 19.688 | 69,801 |
| Dec 12 UTC | CoreCLR | 22.976, 15.914, 15.949 | 17.183 | 26.124 | 29.788 | 72,117 |
| Dec 12 UTC | NativeAOT | 12.913, 12.316, 12.461 | 12.560 | 14.565 | 24.093 | 72,117 |

The runs had no concurrent audit, build or test workload. Before the first pair, total host CPU averaged 27.9% and peaked at 36.3% over ten samples. Before the second pair, four host windows averaged 27.6–34.3% with peaks of 47.9–61.7%, above the target of 20% average and 35% peak. The fixture date crossed UTC midnight between pairs, and the response sizes show that only within-pair payload sizes match. All twelve rounds passed. The Phase 0 median of 127.135 ms did not recur. Host contention and ordinary timing variation remain plausible contributors, and these runs cannot isolate the earlier cause. No Calendar application code or budget changed. [Final CoreCLR samples](H:/Projects/tsu-audit-f8b2/reports/phase-0.1/calendar-quiet-jit.json), [final NativeAOT samples](H:/Projects/tsu-audit-f8b2/reports/phase-0.1/calendar-quiet-aot.json), [host samples](H:/Projects/tsu-audit-f8b2/reports/phase-0.1/calendar-quiet-host.json)

### Closure change paths

- Server JSON paths are listed in the warning table. The other backend changes are the [server project warning configuration](../MediaTracker.Server/MediaTracker.Server.csproj), [storage runtime probe](../scripts/verify_native_storage.py), and [cache expiry fixtures](../MediaTracker.Tests/SearchCacheServiceTests.cs).
- Flutter changes are in the [header](../tsundoku-flutter/lib/widgets/layout/header.dart), [header regression test](../tsundoku-flutter/test/widgets/layout/header_test.dart), [screenshot fixture](../tsundoku-flutter/test/screenshots/docs_screenshots_test.dart), and the nine reviewed files in the [golden directory](../tsundoku-flutter/test/goldens/goldens/). The [capture orchestrator](../scripts/capture_docs_screenshots.dart) checks shutdown before publishing staged images.
- Audit changes are in the [Taskfile](../Taskfile.yml), [audit runner](../scripts/audit_runner.dart), [Calendar payload probe](../scripts/measure_api_payloads.dart), [advisory scanner](../scripts/security_audit.dart), [tooling regression tests](../scripts/test_audit_tooling.py), and [reproduction guide](TESTS_AND_AUDIT_GUIDE.md).

### Prioritized remediation after closure

| Priority | Remaining item |
| --- | --- |
| P0 | No application-critical defect was confirmed by the checks run. |
| P1 | Triage the exposed Dapper, Serilog and FluentValidation trim/AOT diagnostics. Verify any reachable dependency paths with published binaries, and run the equivalent NativeAOT and smoke checks on Linux. |
| P2 | Keep public-provider integration and filesystem watcher timing visible as separate sources of test variability. Add deterministic timestamp or watcher control where tests fail reproducibly. Keep the existing provider smoke coverage. |
| P2 | Review SDK and native plugin security through their own advisory sources, and independently review package drift and broader secret scanning. The Pub check closes the package-version lookup gap only. |
| P2 | Preserve the Calendar budget and investigate if comparable runs reproduce the Phase 0 miss. Use a quieter worker and the same UTC fixture date for comparisons. |
| P3 | Resolve existing Dart and C# format drift and the 44 comment-policy findings in dedicated changes. Keep client/GPU and combined resource measurements, OS-cold and warm relaunch baselines, and hosted package workflow evidence on the engineering backlog. |

Recommended order is dependency AOT diagnostics and cross-platform artifact validation, then remaining test determinism and security coverage, followed by format and broader measurement work. The Phase 0 findings above remain the historical record.

## Phase 0.2 quality gate closure

The verification snapshot starts at `dev` commit `4a458428504ca095bd5e2853e0c075562047e704` with the Phase 0 through 0.2 engineering changes overlaid in a disposable checkout. Unrelated working-tree drafts were kept out of the audit snapshot. Windows used Task 3.54.0, .NET SDK 10.0.404, Flutter 3.50.1, and its Dart 3.14.0 SDK. The evidence directory is `H:/Projects/tsu-audit-f8b2/reports/phase-0.2`.

### Formatter and localization gate causes

- The exact `dart format --output=none --set-exit-if-changed` audit arguments independently reproduced drift in **406 of 512 files**. The report lists 14 scripts, 202 tests and 190 Flutter library files, including one generated file. Changes include SDK-selected line breaks, indentation and trailing commas. The direct shell and audit use the same Flutter-bundled Dart 3.14.0 and cover the same three directories. Running the formatter also exposed **16 multiline unbraced statements** under the existing analyzer rule. The targeted brace fix preserves control flow. [Initial Dart diagnostic](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/dart-format-before.log), [exact affected files](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/dart-format-files.txt)
- The prior `.NET` log reported **19 C# files** and only `WHITESPACE` errors. These were primarily multiline initializers, declaration spacing and indentation. The solution's normal formatter and `.editorconfig` remain authoritative. `dotnet format whitespace --include` was used only for the repair, with the original solution-wide `dotnet format --verify-no-changes` retained as the gate. A comparison confirmed identical non-whitespace content for the 19 files. [Exact affected C# files](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/dotnet-format-files.txt)
- All **44** localization failures were Cyrillic developer comments. The guard deliberately detects them, and its test explicitly asserts that behavior. Two comments were in [Home](../tsundoku-flutter/lib/views/home_view.dart) and 42 in the [background jobs modal](../tsundoku-flutter/lib/widgets/layout/background_jobs_modal.dart). The comments were translated to English. The guard, existing Russian and English resources, and application text were preserved. [Original file and line violations](H:/Projects/tsu-audit-f8b2/reports/baseline-96748245/localization-guard.log)

### NuGet and Pub command evidence

Phase 0.1 discarded the underlying stdout and stderr. It establishes a failed exit from both tools and leaves the original network or process cause unknown. Before editing the scanner, both unchanged package commands and `task security` passed with `HEADLESS=true` from the same checkout and working directories. Host DNS resolved the public endpoints. A controlled refusal reproduced an exit 1 and an unavailable service index from NuGet, and exit 69 with a Pub socket error. A separate NuGet HTTP-source test returned an explicit source configuration error. The controlled failures establish distinct failure signatures and do not establish the cause of the earlier incident. [NuGet refused connection](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/nuget-network-before.log), [Pub refused connection](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/pub-refused-before.log), [unchanged task success](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/task-security-before.log)

The [scanner](../scripts/security_audit.dart) now captures separate stdout and stderr plus exit, duration, working directory and command per attempt. It preserves inherited network and SDK configuration, runs the commands sequentially, retries once when the output identifies a network failure, and bounds each attempt at three minutes. A timeout terminates the child tree and remains a failure. Feed, tool, timeout and invalid or incomplete result errors have distinct dispositions. Dependency drift is informational only after a valid response. NuGet checks that all solution projects are present. `task audit` stores security evidence alongside its own manifest. A [regression test](../scripts/test_audit_tooling.py) exercises recovery on a simulated refusal, a non-retriable tool failure and timed process termination.

### NativeAOT dependency warning dispositions

Published `win-x64` using `-p:TrimmerSingleWarn=false` to expand the four package summaries into method diagnostics. The expanded run produced 48 dependency diagnostics and no application-owned diagnostics. Package versions and analyzer settings were preserved. The separate runtime probe used the published artifact and isolated data. [Expanded compiler log](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/aot-detail.log), [runtime stack](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/aot-disposition-server.log)

| Package | Summary and affected paths | Reachability, risk, and disposition |
| --- | --- | --- |
| Dapper 2.1.66 | **IL2104**. Legacy `DefaultTypeMap` reflects over constructors, setters and fields. Parameter generation, dynamic row descriptors and runtime member discovery produce IL2046, IL2060, IL2067, IL2070, IL2075, IL2080 and IL2092. | `/api/media/stats` reaches Dapper's legacy deserialization pipeline. Trimmed members can break reflection-based mapping. The runtime probe hit the dynamic-code failure first, so a separate trim-only failure was not established. Dapper.AOT 1.1.0 is already enabled. Review the non-intercepted call and native regression coverage before considering a package update. [Dapper fallback issue](https://github.com/DapperLib/Dapper/issues/2232), [interceptor scope](https://aot.dapperlib.dev/gettingstarted) |
| Dapper 2.1.66 | **IL3053**. IL3050 identifies `GetTypeDeserializerImpl`, `CreateParamInfoGenerator`, `AddTypeHandlerCore`, `StructuredHelper`, generic reader paths and other legacy helpers. | **Confirmed Windows and Linux NativeAOT failure.** `GET /api/media/stats` returns **500** with `PlatformNotSupportedException` from `GetTypeDeserializerImpl`. The handler uses runtime SQL and `DynamicParameters`. Upgrade review must demonstrate that the affected call works on both native artifacts. The upstream diagnostic suppression does not fix that runtime call. A statically interceptable SQL call or the project's existing explicit SQLite mapping are options for the application hardening phase. [Affected handler](../MediaTracker.Server/Features/Media/GetMediaStats/GetMediaStatsHandler.cs), [upstream change](https://github.com/DapperLib/Dapper/pull/2233), [Linux runtime stack](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/desktop-server.log) |
| Serilog 4.3.0 | **IL2104**. IL2067 occurs at `PropertyValueConverter.TryConvertStructure` when an unannotated type is passed to the reflection-based property collector. | Serilog's standard console and file sinks and scalar HTTP request logging are active. Reflection-based destructuring can lose properties after trimming. The reviewed log templates do not request `{@...}` destructuring, and scalar runtime logging worked. Upstream 4.3.1 carries the transitive MSBuild feature switch fix. If evaluating that version, test both log sinks and any intended structured object output because disabling reflection changes formatting. [Serilog issue](https://github.com/serilog/serilog/issues/2194), [4.3.1 release](https://github.com/serilog/serilog/releases/tag/v4.3.1) |
| FluentValidation 12.1.1 | **IL3053**. IL3050 identifies `EnumValidator<T,TProperty>.EvaluateFlagEnumValues` using `Enum.GetValues(Type)`. | `UpdateStatusRequestValidator` reaches enum validation with the ordinary `MediaStatus` enum. It lacks `[Flags]`, so the flagged-value path is not taken for that rule. A native request with status 99 was rejected with 400, and status 2 returned 204. A future Flags rule could reach the unsupported array-instantiation branch. The current upstream changelog lists no equivalent fix for this code path. Keep the warning visible and retest if the enum rules or dependency change. [Upstream implementation](https://github.com/FluentValidation/FluentValidation/blob/12.1.1/src/FluentValidation/Validators/EnumValidator.cs), [changelog](https://github.com/FluentValidation/FluentValidation/blob/main/Changelog.txt) |

### Linux-specific tooling corrections

The first build on Ubuntu 24.04.5 under WSL2 failed at `set -euo pipefail`. The committed shell script was LF, but the Windows worktree overlay carried CRLF into the Linux checkout. [Git attributes](../.gitattributes) now enforce LF for shell scripts across checkouts. The release script itself was normalized without changing commands. The [artifact smoke check](../scripts/smoke_test_artifact.dart) now looks for the Linux AOT snapshot at `ui/lib/libapp.so` and the Windows snapshot at `ui/data/app.so`, matching the two CMake install layouts. Both checks still require the executable, AOT snapshot and OpenAPI file. [Initial Linux failure](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/crlf-before-package.log), [Linux CMake install](../tsundoku-flutter/linux/CMakeLists.txt), [Windows CMake install](../tsundoku-flutter/windows/CMakeLists.txt)

The minimal Ubuntu image also needed GNU Make for `media_kit_libs_linux`'s nested mimalloc build. The interrupted nested build left a nonempty directory without `mimalloc.o`. The plugin interpreted that directory as built and omitted the Ninja target that could recreate the object. Installing Make and moving only that generated scratch directory aside allowed the Flutter Release build to complete. The locked plugin and its CMake configuration were preserved. [Missing Make](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/make-before-package.log), [stale mimalloc build](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/mimalloc-before-package.log)

### Before and after verification

| Check | Phase 0.1 | Phase 0.2 |
| --- | --- | --- |
| Dart formatting | 406 of 512 files would change. | 512 checked, zero changes. The audit and local workspace checks both passed. |
| .NET formatting | Whitespace errors in 19 files. | Solution-wide verification passed with the same SDK and arguments. |
| Localization | 44 Cyrillic developer-comment violations. | Full-source guard passed. Architecture tests passed, including English and Russian key parity. |
| Analysis and tests | Flutter and Dart analysis passed. 773 deterministic backend, one live provider and 1,439 Flutter tests passed. | Zero analyzer issues after formatting and brace fixes. The same test totals passed, including all 12 architecture guards and 13 engineering script tests. The one Flutter skip is the opt-in documentation capture, verified in Phase 0.1. |
| Coverage | Flutter 80.53% lines. Backend 59.6% lines and 55.7% branches. | Windows standard run measured Flutter **80.18% lines (40,845/50,939)** and backend **59.6% lines (27,523/46,170)** and **55.8% branches (14,807/26,548)**. Formatting changes the number and placement of instrumented lines. These differences do not establish a behavioral coverage gain or loss. |
| Advisory and drift checks | NuGet and Pub drift exited nonzero inside the audit. Standalone follow-up passed. | The updated scanner passed standalone and inside the diagnostic audit, with per-attempt evidence. NuGet returned no known advisories across four projects. Pub reported 17 upgradable versions among 37 listed dependencies. OSV returned no matches for 148 exact Pub versions. The five SDK dependencies remain outside the Pub feed. [Scanner evidence](H:/Projects/tsu-audit-f8b2/reports/baseline-c4ca5fd0/security-audit.json) |

The Phase 0.2 diagnostic `task audit` propagated failures through Task as exit **201**, with runner exit **1**. The final standard `task audit` returned **0** from both layers, with **19 passing checks** and the expected `NOT RUN` entry for the opt-in package, smoke and performance group. Both package commands passed on their first attempt within the combined audit. The run retained a fresh manifest, individual check logs, TRX/Cobertura, LCOV, and per-attempt dependency logs. [Diagnostic manifest](H:/Projects/tsu-audit-f8b2/reports/baseline-c4ca5fd0/results.json), [final standard report](H:/Projects/tsu-audit-f8b2/reports/baseline-6f504a47/AUDIT_REPORT.md), [final security evidence](H:/Projects/tsu-audit-f8b2/reports/baseline-6f504a47/security-audit.json)

The first successful `task audit -- --full` returned **0** with **29 passing checks and no skipped gates**. Windows portable packaging, the artifact smoke, six native JSON storage paths, seven microbenchmark budgets, the 500-row stress run, server memory and payload measurements, SQLite integrity, diagnostic tool restore, and EventPipe profiling all completed. The Calendar measurement in this default payload run was **12.234 ms median** from three samples on the 500-row fixture. The three-round Phase 0.1 Calendar measurements remain separate. [Full baseline report](H:/Projects/tsu-audit-f8b2/reports/baseline-ceb0af90/AUDIT_REPORT.md), [payload measurements](H:/Projects/tsu-audit-f8b2/reports/baseline-ceb0af90/api-payloads.log)

The post-run filesystem check exposed two cleanup defects even though every gate passed. Settings tests could retain SQLite pool handles and suppress a failed deletion. The file watcher test could also finish while the same reload was still synchronizing SQLite. [The test fixture](../MediaTracker.Tests/SettingsJsoncTests.cs) now disables pooling for its database, waits for the serialized reload after asserting the watcher outcome, and reports a deletion error as a test failure. [The stress tool](../scripts/stress_test.dart) now waits for its server to exit and removes per-count fixture directories on success and failure. Its generated cover pool stays in the report directory. [Dart recursive deletion semantics](https://api.dart.dev/dart-io/Directory/deleteSync.html)

After the cleanup corrections, all 15 settings tests and three additional watcher runs passed with zero new temporary settings directories. A fresh 500-row stress run passed with its data directory removed and all 2,000 report covers preserved. Removed 26 verified fixture directories left by the earlier Phase 0.2 runs. [Settings cleanup verification](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/settings-cleanup-final.log), [stress cleanup verification](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/stress-cleanup.log), [residue cleanup record](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/windows-fixture-cleanup.log)

The final `task audit -- --full` rerun after these changes again exited **0** from Task and the runner, with **29 passing gates and zero skipped gates**. It passed 773 deterministic .NET tests, the separate live provider test, 1,439 Flutter tests, 12 architecture guards, and 13 engineering script tests. The one optional Flutter documentation capture remained an explicit widget-test skip. Final coverage was **80.18% Flutter lines (40,845/50,939)**, **59.6% backend lines (27,509/46,170)** and **55.8% backend branches (14,806/26,548)**. Both dependency commands returned zero on their first attempt, and OSV Pub completed. The post-run scan found zero new disposable fixture directories, zero package staging directories and no tracked fixture server still running. The final stress fixture was gone with all 2,000 report covers retained. [Final full report](H:/Projects/tsu-audit-f8b2/reports/baseline-5da7cc0f/AUDIT_REPORT.md), [final cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/windows-final-cleanup.log)

### Linux artifact results

Executed on Ubuntu **24.04.5 LTS** x64 under WSL2 kernel **6.18.58.1**, with .NET SDK **10.0.405**, Flutter **3.50.1** and Dart **3.14.0**. The application and build caches ran on the distro filesystem in a disposable non-root account. This is Linux execution evidence. Native hardware, Wayland and FUSE mounting were outside the run.

| Check | Result |
| --- | --- |
| Linux Release packaging | `bash ./build.sh --target linux` returned 0 and produced the portable folder and `dist/Tsundoku.AppImage`. The CoreCLR schema build reported zero warnings and exported 125 API paths. Linux NativeAOT published with the same four visible dependency summaries as Windows. [Package log](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/package.log) |
| Artifact layout and native libraries | Verified x86-64 ELF server, Flutter launcher and `ui/lib/libapp.so`. The two executables and installer scripts were mode `0755`, and the server exposed `$ORIGIN/lib` in its ELF search path. `ldd` showed no missing libraries on this runner. [Artifact and dependency evidence](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/run-clean.log) |
| Server and SQLite | Packaged artifact smoke passed the four built-in routes and graceful HTTP 204 shutdown. The Linux native storage probe passed all six Phase 0.1 JSON paths. The executable AppImage independently started in extraction mode, initialized an isolated SQLite database with `integrity_check = ok`, served the empty library and exited cleanly. [Portable smoke](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/smoke.log), [NativeAOT storage](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/native-storage.log), [AppImage probe](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/appimage.log) |
| Flutter desktop and API | The initial bare Xvfb session aborted in `flutter_secure_storage` with `LibsecretError`. The supported rerun used Xvfb and a private D-Bus session with an unlocked synthetic GNOME Keyring. The actual `Tsundoku` window appeared and the client made successful `/api/settings`, `/api/media`, and other requests to the Linux fixture. The extra `/api/media/stats` request reproduced the Dapper 500 separately. Shutdown returned 204 and the server exited zero. [Initial Flutter failure](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/no-keyring-flutter.log), [final desktop probe](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/desktop-final.log), [Linux secure storage requirements](https://pub.dev/documentation/flutter_secure_storage_linux/latest/) |
| Installation and update | Install and reinstall preserved the synthetic portable data and storage selection. Uninstall removed desktop shortcuts and honored retention. `update-tsundoku.sh` rebuilt and copied the release, created a byte-identical synthetic backup, and preserved the target database marker and connection, settings and storage files. The updater had no active user service to restart. [Install/reinstall/uninstall](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/install.log), [update](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/update.log) |

The probe processes and temporary Linux fixture directories were gone at cleanup. The disposable WSL instance was unregistered after confirming the path of its virtual disk. Only logs, measurements and reproduction evidence were retained. No production data was used. [Cleanup record](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/linux/cleanup.log)

### Prioritized remediation after Phase 0.2

| Priority | Remaining item |
| --- | --- |
| P0 | No application-wide startup, security or data-loss failure was confirmed by this run. |
| P1 | Correct the NativeAOT `/api/media/stats` failure and add an end-to-end Windows and Linux native regression. The existing packaged smoke routes do not cover the failing handler. Review the remaining Dapper fallback diagnostics before declaring broader trim compatibility. |
| P2 | Evaluate upstream Serilog and FluentValidation dispositions against real native paths when making a justified dependency change. Keep warnings visible. Record or improve Linux desktop behavior when the Secret Service is missing, while preserving the normal keyring-backed behavior. |
| P2 | Preserve separate public-provider integration coverage and address reproducible filesystem watcher timing issues. Continue SDK and native plugin advisory coverage and repository-history secret auditing separately from the lockfile queries. |
| P2 | Revisit Calendar profiling only if equivalent isolated runs reproduce the Phase 0 budget miss. Retain the current gate and compare on a quieter host. |
| P3 | Validate hardware desktop and Wayland behavior, AppImage FUSE mounting, active user service restarts, and hosted release workflows on appropriate runners. Client/GPU, combined resource, and OS-cold baselines remain outside the current measurements. |

Begin with the confirmed native stats defect, then address remaining compatibility and infrastructure gaps as their dedicated phases permit. Earlier application findings remain in the historical backlog. No application hardening started during this closure.

## Phase 1A NativeAOT statistics compatibility

Tsundoku **0.9.0** at base commit `4a458428504ca095bd5e2853e0c075562047e704` on `dev`, with the Phase 0 backend changes and the Phase 1A patch applied to isolated verification checkouts. Windows x64 used Windows 11 build 26300 and .NET SDK 10.0.404. Linux x64 used Ubuntu 24.04.5 LTS on WSL2 kernel 6.18.58.1 and SDK 10.0.405. Server processes ran on loopback with fresh disposable SQLite data.

### Root cause

`MediaEndpoints` routes `GET /api/media/stats` to `GetMediaStatsHandler.HandleAsync`. That handler used `QueryFirstOrDefaultAsync<MediaStatsRow>` for the one-row SQLite aggregate. The promoted book filters determine the parameter names at runtime. Dapper.AOT 1.1.0 looks for a public `DynamicParameters.AddParameters(IDbCommand)` entry point to bind that bag and leaves the call on vanilla Dapper when the referenced Dapper version lacks it (`DAP052`). Dapper 2.1.66 lacks that entry point. The generated source had no interceptor for this aggregate, even when there were no filters. The Windows pre-fix executable returned HTTP 500 for both an empty database and a completed-book fixture. [Endpoint](../MediaTracker.Server/Common/Endpoints/MediaEndpoints.cs), [Dapper.AOT 1.1.0 analyzer source](https://github.com/DapperLib/DapperAOT/blob/0e071bf05e54caecfa98c885b075fa3e247f3ecc/src/Dapper.AOT.Analyzers/CodeAnalysis/DapperAnalyzer.cs#L858-L871), [empty reproduction](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-original-regression.log), [book reproduction](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-pre-probe.log)

```text
System.PlatformNotSupportedException: Dynamic code generation is not supported on this platform.
System.Reflection.Emit.ReflectionEmitThrower.ThrowPlatformNotSupportedException()
Dapper.SqlMapper.GetTypeDeserializerImpl(...)
Dapper.SqlMapper.TypeDeserializerCache.GetReader(...)
Dapper.SqlMapper.GetDeserializer(...)
Dapper.SqlMapper.<QueryRowAsync>...MoveNext()
MediaTracker.Server.Features.Media.GetMediaStats.GetMediaStatsHandler.<HandleAsync>...MoveNext()
```

The original NativeAOT publish identified the failing `DynamicMethod` constructor in `GetTypeDeserializerImpl` as IL3050. The SQL reached the result materialization step. The failure occurred when Dapper tried to emit a mapper for the row. The same probe reproduced HTTP 500 and the same stack on a fresh pre-fix Linux NativeAOT publish. [Original Windows stack](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-original-regression-server.log), [original Windows publish diagnostics](H:/Projects/tsu-audit-f8b2/reports/phase-0.2/aot-detail.log), [original Linux stack](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-original-server.log), [original Linux publish diagnostics](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-before-publish.log)

### Dapper impact and remediation

Matched the server's Dapper call sites to the compiler's `InterceptsLocation` entries and inspected the generated command and row factories. The 86 generated dispatch sites comprise 68 writes or commands, 3 scalars and 15 queries. The pre-fix aggregate was the one additional executable call with no interceptor.

| Path | Disposition |
| --- | --- |
| Basic statistics aggregate and promoted book parameters | Confirmed incompatible before the fix. The aggregate now uses a `SqliteCommand`, the existing promoted-category parameter binder and typed `SqliteDataReader` access. SQL and aliases, nullable sums, the Int64 total, fractional-hour accumulation before truncation, and group counting are preserved. The old Dapper-specific binder overloads had no other callers and were removed. |
| TV episode scalar and the other generated scalars | Compile-time interceptors verified. The native statistics fixture exercises the episode scalar with two seasons. |
| External relations, franchise grouping/suggestions/blacklist/relation scan, creator summaries, pending matches, media progress and season progress projections | Compile-time typed materializers verified. The generated code has explicit row factories for projections including `MediaItemRow`, `TvSeasonRow` and franchise rows. The interpolated progress update also has a generated parameter factory. |
| Advanced and taste statistics | The main reads already use typed SQLite access and static calculators. Both endpoints are included in the published-binary regression with the grouped fixture. |
| Custom conversions, multi-mapping and runtime delegate paths | No application call sites for Dapper multi-mapping, `QueryMultiple`, runtime type-map registration or runtime type-handler registration were found. The four legacy Guid/DateTime handler declarations are unregistered. A future use of those hooks or a new fallback would require native verification. |

This keeps generated Dapper for the other paths. The audited call sites have compiler-level dispatch evidence. The native probe exercises representative paths and does not provide complete runtime coverage of all 86 sites. [Handler](../MediaTracker.Server/Features/Media/GetMediaStats/GetMediaStatsHandler.cs), [shared binder](../MediaTracker.Server/Infrastructure/Persistence/PromotedSubcategorySql.cs), [Dapper.AOT generated code](https://aot.dapperlib.dev/generatedcode)

### Regression and verification

The existing `native-storage-json` audit gate now asserts the complete 13-field integer JSON response across five fixture states. It covers empty data, a single item with null progress, mixed statuses and media, promoted genre/format/tag filters, and both franchise counting modes. The mixed fixture totals 12 items, 7 completed, 190 pages, 40 chapters and 7 TV episodes. Two fractional game-hour values total 2.5 before conversion to the API's integer value of 2. Grouping reduces the title count to 11 and completed count to 6 while preserving those progress totals. The test also checks the advanced and taste statistics endpoints and retains the existing JSON storage checks and graceful shutdown requirement. [Native regression](../scripts/verify_native_storage.py), [reproduction commands](TESTS_AND_AUDIT_GUIDE.md#verify-the-published-nativeaot-statistics-path)

| Verification | Result |
| --- | --- |
| Windows x64 Release NativeAOT | Publish exit 0. The previous binary failed the regression with HTTP 500. The fixed PE x86-64 binary passed all five basic statistics assertions with HTTP 200, both sibling endpoints, all existing storage checks and shutdown HTTP 204 with process exit 0. CLI self-check also returned 0. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-publish.log), [probe](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-native-probe.log), [server](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-native-server.log), [self-check](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-selfcheck.log) |
| Linux x64 Release NativeAOT | The freshly published pre-fix executable failed the regression with HTTP 500. The fixed ELF64 x86-64 binary passed all five basic statistics assertions with HTTP 200, both sibling endpoints, all existing storage checks and shutdown HTTP 204 with process exit 0. A repeat publish and probe returned 0 from the Linux command and the Windows WSL launcher. CLI self-check returned 0. `ldd` reported no missing libraries on this runner. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-after-publish.log), [repeat probe](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-repeat-probe.log), [server](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-repeat-server.log), [ELF header](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-after-elf.log), [self-check](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-selfcheck.log) |
| Debug CoreCLR backend | 773 deterministic tests passed, including statistics handler and HTTP integration fixtures. 1 separate live-provider test passed. Zero failed or skipped. Coverage was 59.6% lines (27,532/46,171) and 55.8% branches (14,811/26,546). [Backend](H:/Projects/tsu-audit-f8b2/reports/phase-1a/backend-tests.log), [live](H:/Projects/tsu-audit-f8b2/reports/phase-1a/backend-live-tests.log), [coverage](H:/Projects/tsu-audit-f8b2/reports/phase-1a/backend-coverage.log) |
| Relevant audit checks | .NET format passed. All 13 engineering script tests passed. The aggregate SQL before and after the patch matched exactly. [Format exit](H:/Projects/tsu-audit-f8b2/reports/phase-1a/dotnet-format.exit), [script tests](H:/Projects/tsu-audit-f8b2/reports/phase-1a/engineering-script-tests.log), [SQL comparison](H:/Projects/tsu-audit-f8b2/reports/phase-1a/stats-sql-parity.log) |

Both post-fix NativeAOT publishes used expanded warning output. The legacy Dapper diagnostics no longer appeared. The two remaining diagnostics were Serilog's IL2067 for reflective structured value capture and FluentValidation's IL3050 for flagged enum validation. No application-owned NativeAOT warnings appeared, and no warning configuration changed. The Linux attempt that reused Debug restore assets produced only a trimmed managed output and was excluded. The final native publish logs record native code generation and the artifact headers confirm the target architecture. [Windows diagnostics](H:/Projects/tsu-audit-f8b2/reports/phase-1a/windows-publish.log), [Linux diagnostics](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-aot-after-publish.log), [pre-fix interceptor inventory](H:/Projects/tsu-audit-f8b2/reports/phase-1a/interceptor-before-inventory.tsv), [fixed interceptor inventory](H:/Projects/tsu-audit-f8b2/reports/phase-1a/interceptor-after-inventory.tsv)

The NativeAOT regression fixtures and server processes were cleaned up on both platforms. The disposable WSL instance was removed after checking the exact registered disk path. [Linux cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-1a/linux-cleanup.log)

### Remaining compatibility and scope

| Priority | Disposition |
| --- | --- |
| P1 | Resolved the published `/api/media/stats` outage from Phase 0.2. The regression remains part of the full audit on either host. |
| P2 | Retain the Serilog and FluentValidation diagnostics for targeted upstream review. For new Dapper call sites or custom handlers, verify the generated dispatch and test affected paths in the published binary. |
| P2–P3 | Carry forward the other Phase 0.2 findings. Full Flutter verification, portable package and installer checks, and physical Linux desktop validation were outside this server-only run. |

## Phase 1B Data integrity and disaster recovery

Tsundoku 0.9.0, base commit `4a458428504ca095bd5e2853e0c075562047e704` on `dev`, with the Phase 0 through Phase 1B changes applied to isolated verification checkouts. Backup and restore tests use synthetic files and SQLite libraries.

### Previous architecture and failure boundaries

The export API used `VACUUM INTO`, closed a temporary ZIP before returning it, and attached delete-on-close cleanup to the download. The restore API extracted into a temporary directory, relied on ZIP traversal checks, checked the SQLite header and validated JSONC before copying. The library used WAL, per-scope SQLite connections and pooling. API keys and provider configuration are loaded from SQLite, with ordinary UI settings stored separately as JSONC. User notes, quotes and attachment indexes live in SQLite. Original covers, thumbnails, gallery images and attachments live under the media and legacy covers directories.

The prior Windows NativeAOT artifact returned HTTP 204 for a valid SQLite file containing an unrelated schema. Reading the active database after that response found the archive's sentinel table and none of the original media records. The test used a disposable library. [Original restore reproduction](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-original-restore.log)

| Confirmed weakness | Root cause and correction |
| --- | --- |
| Restore could lose committed transactions or install half a library | Pool clearing leaves in-use handles open. The live restore deleted WAL and SHM, overwrote the DB, then deleted and copied the asset folders and reloaded settings. Startup now acquires the data-directory lock, installs with a recoverable journal, and opens SQLite only after moving the database and all sidecars as one recoverable set. |
| Unsupported or incomplete archives could pass validation | A valid SQLite signature says little about readable pages or relationships. A current schema version stamp also failed to expose a missing application table. Duplicate ZIP members overwrote earlier files. Staging now checks paths and types, sizes, CRCs, hashes when present, SQLite integrity and foreign keys, and required tables and columns against a schema produced by the application's initializer. Older supported schemas migrate on the staged copy. Settings and asset checks run before staging becomes pending. |
| A closed ZIP could contain an inconsistent library | SQLite export was already transactionally consistent. The asset capture and verification were separate from the DB snapshot with no coordination. Export now holds the media-write gate while collecting the SQLite snapshot and attached files, validates the referenced content, flushes and reopens the ZIP, and serves the download only after verification. [SQLite VACUUM INTO](https://sqlite.org/lang_vacuum.html), [SQLite WAL and sidecars](https://www.sqlite.org/wal.html) |
| Local storage migration could overwrite a second library and remove the source | Checkpoint followed by file copy could race with active writes. Migration also deleted existing destination files and recursively removed a first-run source folder. The destination must now be unused and locked. Migration creates SQLite snapshots, copies files without overwriting destination content, retains the source and publishes the storage selection only after copying. |

```mermaid
flowchart LR
    A["Live SQLite and media"] --> B["Hold media-write gate and capture SQLite snapshot"]
    B --> C["Write temporary ZIP with manifest"]
    C --> D["Check SQLite integrity and archive contents"]
    D -->|Verified| E["Return completed download"]
    D -->|Error or cancellation| F["Close temporary output and return failure"]
    E --> G["Desktop flushes temporary file and renames into place"]
```

```mermaid
stateDiagram-v2
    [*] --> Staging: Upload under the live library
    Staging --> Ready: Validated and published as pending
    Staging --> [*]: Reject or abandon without switching
    Ready --> Installing: Next startup under the data lock
    Installing --> Verifying: Retain old files and install staged components
    Verifying --> Committed: Verify files and complete startup initialization
    Installing --> RolledBack: Installation failure or next start after interruption
    Verifying --> RolledBack: Next start without a commit marker
    RolledBack --> [*]: Previous library opens
    Committed --> [*]: Restored library opens and previous files remain retained
```

### Format, compatibility and consistency

Version 1 keeps the existing ZIP entries `database.db`, optional `settings.jsonc`, `media/` and `covers/`. `manifest.json` records the format, application and SQLite schema versions, UTC creation time, and exact file names, byte lengths and SHA-256 digests. Empty media directories are represented explicitly. Legacy archives without a manifest still use ZIP CRCs and the same SQLite, path, size, settings and asset checks. Legacy JSONC-less restores reconcile settings from SQLite at startup. SHA-256 and CRC detect corruption and inconsistency. Anyone who can replace the archive can also replace its manifest. Encrypted provider credentials depend on the installation's separate key.

Every recognized local cover, gallery and attachment reference must resolve in the archive. Attachments also match the byte count in their database record. Missing or zero-byte referenced files block installation. Remote-only covers and unreferenced files are allowed. Unreferenced files are copied and retained. An application-generated ZIP records the actual bytes at capture time. For legacy images, CRC and nonzero size alone cannot prove that a file was already complete when the old backup was made. An archive can hold up to 100,000 ZIP entries and 32 GiB of expanded data, with a 4 GiB individual payload ceiling and smaller settings and manifest limits.

### Installation and rollback

HTTP 202 queues the validated archive for restart and HTTP 409 preserves an existing pending restore. The journal lives on the data volume under `.restore-<database filename>/`. Before moving a live component, startup records which originals exist. It moves the originals and SQLite sidecars into `previous/`, installs staged files by rename, verifies installed hashes and commits after database/settings initialization. Restart before that commit rolls back the incomplete transaction, including any sidecars from the new generation. A second interruption during rollback can resume using the remaining previous paths. Linux flushes the affected directories after each rename. Windows uses a write-through rename without a cross-volume copy fallback. A failed rollback blocks startup and retains the journal for recovery. Previous copies remain available after successful restore.

Data-directory locking covers cooperating Tsundoku processes. An independent process editing the same files or database directly must be stopped before restore. A wholly failed disk, noncompliant filesystem or controller that loses acknowledged writes still requires a separate backup. The desktop client downloads into temporary sibling storage before publishing the chosen file. Browser and mobile save operations use the platform's download or document provider. [Recovery runbook](TESTS_AND_AUDIT_GUIDE.md#verify-backup-and-restore), [Dart desktop rename implementation](https://chromium.googlesource.com/external/github.com/dart-lang/sdk/%2B/refs/heads/main/runtime/bin/file_win.cc)

### Affected code

- [Backup service](../MediaTracker.Server/Infrastructure/Storage/BackupService.cs) orchestrates snapshots and staging. [Archive verification](../MediaTracker.Server/Infrastructure/Storage/BackupArchive.cs), [database and asset validation](../MediaTracker.Server/Infrastructure/Storage/BackupDatabase.cs) and [restore journal](../MediaTracker.Server/Infrastructure/Storage/BackupRestoreTransaction.cs) cover the corresponding failure boundaries.
- [Server startup](../MediaTracker.Server/Program.cs), [storage paths and locking](../MediaTracker.Server/Infrastructure/Storage/AppPaths.cs), [SQLite initialization](../MediaTracker.Server/Infrastructure/Persistence/SqliteSchemaInitializer.cs) and [settings endpoints](../MediaTracker.Server/Common/Endpoints/SettingsEndpoints.cs) coordinate offline recovery and migration. [Image storage](../MediaTracker.Server/Infrastructure/Storage/ImageStorageService.cs), [attachment storage](../MediaTracker.Server/Features/Media/ManageAttachments/AttachmentManager.cs) and [library reset](../MediaTracker.Server/Features/Settings/ResetData/ResetDataHandler.cs) share the media-write gate.
- The [Flutter backup panel](../tsundoku-flutter/lib/features/settings/tabs/backup_tab.dart) distinguishes staged from completed restores. The [desktop save path](../tsundoku-flutter/lib/shared/platform/platform_service_io.dart) publishes completed backup bytes with a same-filesystem rename.
- [Backend restore tests](../MediaTracker.Tests/BackupRestoreTransactionTests.cs), [HTTP backup tests](../MediaTracker.Tests/BackupServiceTests.cs), the [NativeAOT recovery probe](../scripts/verify_native_backup.py) and the [audit runner](../scripts/audit_runner.dart) exercise both normal and failure paths.

### Fault injection

| Fault or boundary | Verification |
| --- | --- |
| Disk full during ZIP write | A throwing output stream fails ZIP creation in the backend test. The Linux probe mounts an 8 MiB temporary volume and records a real ENOSPC. The first run exposed a cleanup flush retry that replaced the specific HTTP error with a generic 500. The fix preserves the original error and continues cleanup. |
| Disk full before extraction | The Linux probe mounts the staging directory on an 8 MiB volume and uploads a larger archive. The preflight rejects the request before replacing anything. |
| Crash during backup or extraction | The NativeAOT probe kills the server as temporary output or extracted SQLite appears. On restart the previously saved archive and live library are intact. No partial extraction becomes pending. |
| Corrupt ZIP, unsafe entries, invalid SQLite or settings, missing media | The backend suite checks duplicate and traversal paths, CRC damage, ZIP symlink entries and invalid settings. The native probe checks invalid archive input, unreadable SQLite, an unrelated SQLite schema and missing local covers. |
| Replacement fails after saving an original component | Backend fault injection throws after the original is saved for each of the database, media, covers and settings replacements. It compares all old files, including WAL, after rollback. |
| Crash during installation and repeated restore | The NativeAOT probe kills startup after the previous database enters the journal, restarts, checks that the original item still exists, then stages and installs a legacy ZIP. The backend fixture also tests rollback of a generation with new WAL and SHM files. |
| Staged files change before startup | The probe alters a staged file after upload. Startup retains that staging as rejected and boots the unchanged live library. |
| Concurrent SQLite activity | The NativeAOT probe holds a read snapshot and an uncommitted write transaction during export. The archive has the complete committed state and excludes the uncommitted update. |

### Verification

| Check | Result |
| --- | --- |
| Windows 11 x64, .NET SDK 10.0.404 | Release NativeAOT publish and the published backup recovery probe both returned 0. The independent native storage and statistics regression also passed. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-complete.log), [backup recovery](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-complete-backup.log), [native storage](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-complete-storage.log) |
| Ubuntu 24.04.5 x64 on WSL2, .NET SDK 10.0.405 | Release NativeAOT publish, normal recovery probe and the independent native storage/statistics probe returned 0. The real 8 MiB disk-limit run also returned 0. Export returned a specific HTTP 400 after ENOSPC and kept the prior archive intact. Restore rejected insufficient staging space before extraction and kept the live library available. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-1b/linux-complete.log), [backup recovery](H:/Projects/tsu-audit-f8b2/reports/phase-1b/linux-complete-backup.log), [disk-limit test](H:/Projects/tsu-audit-f8b2/reports/phase-1b/linux-complete-low-space.log), [native storage](H:/Projects/tsu-audit-f8b2/reports/phase-1b/linux-complete-storage.log) |
| Backend regression suite | 781 deterministic tests and 1 separate live-provider test passed. Zero failed or skipped. [Backend](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-backend-complete.log), [live provider](H:/Projects/tsu-audit-f8b2/reports/phase-1b/windows-live-complete.log) |
| Flutter and engineering checks | All 11 backup-panel widget tests and 13 Python tooling tests passed. Flutter analysis, localization guard, Dart audit-runner analysis and .NET formatting passed. [Widgets](H:/Projects/tsu-audit-f8b2/reports/phase-1b/flutter-backup-final.log), [Flutter analyzer](H:/Projects/tsu-audit-f8b2/reports/phase-1b/flutter-analyze.log), [tooling tests](H:/Projects/tsu-audit-f8b2/reports/phase-1b/python-tests.log), [format exit](H:/Projects/tsu-audit-f8b2/reports/phase-1b/dotnet-format-final.exit) |

Both publishes retained the existing Serilog IL2067 and FluentValidation IL3050 diagnostics, with zero new application-owned NativeAOT warnings. The native fixtures, test-server processes and temporary volumes were removed. The disposable WSL instance was unregistered after checking its exact disk path. Production data and `Databases/` were outside the verification fixtures. [Linux cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-1b/linux-cleanup.log)

### Remaining risks and backlog

| Priority | Disposition |
| --- | --- |
| P0–P1 | Resolved the confirmed live restore overwrite and missing-schema acceptance. Keep the subprocess crash and low-space cases in the regression matrix. |
| P2 | Retained previous generations and crash-abandoned staging consume space. Provide explicit, reviewable retention controls if operational evidence warrants them. Large multipart uploads and the ZIP index also have memory costs that the expanded-data limit does not measure. |
| P2 | A different installation requires its matching encryption key to recover stored provider credentials. Older backups can contain already damaged images without an independent expected digest. Continue the unrelated Phase 0.2 and Phase 1A findings in their original backlog. |
| P3 | Validate hardware power failures, network filesystems, mobile/browser publication and interactive desktop picker behavior separately. Storage relocation was compiled and covered by the existing backend regression suite. The crash probes target backup and restore, and the full portable-package audit was outside this phase. |

## Phase 2 — Security hardening

Tsundoku 0.9.0, `dev` at `4a458428504ca095bd5e2853e0c075562047e704` plus the current working tree, 2026-12-12. The phase applied controls for server-side file opening, same-origin attachments, outbound DNS and HTTP redirects, token delegation, diagnostics, update verification, backup staging privacy and client cover credentials. The [security assessment](SECURITY_ASSESSMENT.md) includes the six deployment scenarios, confirmed findings, affected files, test matrix and outstanding risks. [Deployment and signing](../SECURITY.md)

The first Windows NativeAOT probe found that rejecting an invalid image URL returned HTTP 500 because the anonymous error response lacked source-generated JSON metadata. The correction preserves the existing `error` field. The next published Windows binary returned HTTP 400 and passed the Host, administrator-scope and revocation tests. A separate managed regression exposed a test that passed a full URL to a host-only helper. The updated test exercises the same URL validator as the endpoint using positive and negative inputs.

The published artifact checks used fresh storage and fixture credentials. Hosted release signing, a production reverse proxy and actual browser profiles were outside the exercised fixtures. The existing Phase 0 through Phase 1B backlog remains in force.

| Verification | Observed result |
| --- | --- |
| Windows x64, Windows NT 10.0.26300, .NET SDK 10.0.404 | Release NativeAOT publish, security and storage probe, and crash-recovery probe passed. The portable smoke also passed using the current Flutter release build and exported OpenAPI. [Native publish](H:/Projects/tsu-audit-f8b2/reports/phase-2/windows-closure-publish.log), [security and storage](H:/Projects/tsu-audit-f8b2/reports/phase-2/windows-closure-storage.log), [backup recovery](H:/Projects/tsu-audit-f8b2/reports/phase-2/windows-closure-backup.log), [portable smoke](H:/Projects/tsu-audit-f8b2/reports/phase-2/windows-portable-smoke.log) |
| Linux x64, Ubuntu 24.04.5 under WSL2, .NET SDK 10.0.405 | Release NativeAOT publish and ELF and native-linkage inspection passed. The security, storage and crash-recovery probes passed. A root-only probe in a disposable 8 MiB tmpfs verified real ENOSPC during export and low-space rejection before extraction. No current Linux Flutter bundle, AppImage or Docker container was built or launched. Earlier overlapping Linux builds shared intermediate outputs and failed in ILC with SIGBUS. The sequential publish and probes succeeded. [Native publish](H:/Projects/tsu-audit-f8b2/reports/phase-2/linux-closure-publish.log), [security and storage](H:/Projects/tsu-audit-f8b2/reports/phase-2/linux-closure-storage.log), [recovery](H:/Projects/tsu-audit-f8b2/reports/phase-2/linux-closure-backup.log), [low space](H:/Projects/tsu-audit-f8b2/reports/phase-2/linux-low-space.log) |
| Managed backend and engineering checks | 804 deterministic tests and one separate live-provider test passed. Thirteen audit tooling tests and the final .NET format check passed. Repository-wide `git diff --check` reports whitespace emitted by slang in generated plural mappings. The check passed with those two generated translation files omitted. [Backend](H:/Projects/tsu-audit-f8b2/reports/phase-2/backend-closure.log), [live provider](H:/Projects/tsu-audit-f8b2/reports/phase-2/backend-live-closure.log), [tooling tests](H:/Projects/tsu-audit-f8b2/reports/phase-2/script-tests.log), [.NET format exit](H:/Projects/tsu-audit-f8b2/reports/phase-2/windows-format-final.exit) |
| Flutter 3.50.1, Dart 3.14.0 | Analysis reported zero issues. All 65 targeted tests passed, including architecture guards, server profiles, covers, backup and updater. Changed-file formatting and the localization comment guard passed. [Analyzer](H:/Projects/tsu-audit-f8b2/reports/phase-2/flutter-verified-analyze.log), [tests](H:/Projects/tsu-audit-f8b2/reports/phase-2/flutter-verified-targeted.log) |
| Dependencies and source screening | NuGet covered four projects with no reported advisories. OSV Pub found no matching records among 148 queried versions, with five dependencies outside the feed. Pub drift was informational and source secret heuristics passed. Native and SDK dependencies require separate provenance and advisory review. [Scan evidence](H:/Projects/tsu-audit-f8b2/reports/phase-2/security-final/security-audit.json) |
| Release workflow | Parsed YAML and checked action pins. Ran the actual signing step locally using disposable key material and verified both detached fixtures. The .NET tests confirmed the verification contract. The hosted release and production key storage remain unverified. [Workflow fixture](H:/Projects/tsu-audit-f8b2/reports/phase-2/release-workflow.log) |

Two known upstream NativeAOT diagnostics remain visible. Neither was suppressed. The full dispositions from Phase 0.2 still apply.

| Dependency | Diagnostic | Disposition |
| --- | --- | --- |
| Serilog 4.3.0 | IL2067 in `PropertyValueConverter.TryConvertStructure` | Keep visible. The checked security logs use primitive structured values. No runtime failure was observed in the smoke checks. |
| FluentValidation 12.1.1 | IL3050 in `EnumValidator.EvaluateFlagEnumValues` | Keep visible. The application's enum-validation call checks media status, which has no flags behavior. No runtime validator failure was observed. |

The test servers stopped cleanly, and the dedicated WSL instance was removed after its registered path was checked. The production library and the repository's `Databases/` directory were outside the fixtures. Full cross-platform GUI packaging, installed update handoff, provider and proxy deployment testing, and broader resource-limit probes remain in the [prioritized backlog](SECURITY_ASSESSMENT.md#remaining-work). [Linux fixture cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-2/linux-cleanup.log)

## Phase 3 — Production readiness and operational hardening

Tsundoku 0.9.0, `dev` at `4a458428504ca095bd5e2853e0c075562047e704` plus the current working tree, 2026-12-12. This phase added an opt-in TLS-only public ingress policy, hardened the Compose runtime, narrowed update enablement and bounded expensive request, archive, image and provider work. [Production readiness assessment](PRODUCTION_READINESS.md), [Remote deployment](REMOTE_DEPLOYMENT.md), [Signing runbook](../SECURITY.md#release-signing)

| Verification | Observed result |
| --- | --- |
| Windows x64, Windows NT 10.0.26300, .NET SDK 10.0.404 | Final Release NativeAOT publish, storage/security, crash recovery and portable smoke passed. The portable smoke used the current server and OpenAPI with the unchanged Windows Flutter binary built in Phase 2. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-native-final-publish.log), [storage](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-native-final-storage.log), [backup](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-native-final-backup.log), [portable smoke](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-portable-smoke.log) |
| Linux x64, Ubuntu 24.04 on WSL2, .NET SDK 10.0.405 | Final Release NativeAOT publish, native linking, storage/security and crash recovery passed. [Publish](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-final-publish.log), [storage](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-final-native-storage.log), [backup](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-final-native-backup.log) |
| Real nginx with synthetic TLS and credentials | Final native binary passed certificate rejection, HTTPS redirect, Host rejection, exact trusted and untrusted forwarding, control-plane denial, authenticated SSE and revocation on a new request. The backend refused connections on the non-loopback interface. [Probe](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-final-remote.log) |
| Linux desktop and AppImage | Built the current Linux Flutter release. Portable smoke, Xvfb X11, headless Weston Wayland, isolated Secret Service, install, in-place reinstall and uninstall passed on WSL2. The pinned AppImage tool packaged the bundle. Extraction startup and a live read-only `fuse.Tsundoku.AppImage` mount passed with SQLite and clean server exit. These were virtual desktop and WSL2 kernel checks. [Portable smoke](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-portable-smoke.log), [X11](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-x11.log), [Wayland](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-wayland-retry.log), [installer](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-install.log), [AppImage extraction](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-appimage-extract.log), [FUSE mount](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-appimage-fuse.log) |
| Linux desktop launcher | The portable server and the FUSE-mounted AppImage both started their bundled Flutter clients under Xvfb. Each client opened a window and used the API, and server shutdown closed the client. Installer inspection found no declared file associations. Panel-integrated tray interaction, geometry restoration and physical desktop validation remain open. [Portable launcher](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-launcher.log), [AppImage launcher](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-appimage-desktop.log) |
| Docker minimum privileges and recovery | The full digest-pinned Dockerfile built successfully on Linux. Its image passed UID/GID 1654, read-only root, writable data and tmpfs, dropped capabilities, no-new-privileges, loopback publication, health, backup and staged restore after graceful stop/start. A separate disposable root-owned bind mount was migrated to UID/GID 1654 and retained its library record. The test containers, network and volume were removed. [Full build](H:/Projects/tsu-audit-f8b2/reports/phase-3/docker-final-build.log), [Compose probe](H:/Projects/tsu-audit-f8b2/reports/phase-3/docker-runtime.log), [bind-mount migration](H:/Projects/tsu-audit-f8b2/reports/phase-3/docker-bind.log) |
| Managed and Flutter verification | 818 deterministic backend tests and the separate live provider test passed. Flutter analysis and 65 targeted tests passed, including architecture guards and profile, cover, backup and updater tests. Python tooling tests passed. [Backend](H:/Projects/tsu-audit-f8b2/reports/phase-3/backend-closure.log), [live](H:/Projects/tsu-audit-f8b2/reports/phase-3/backend-live-closure.log), [Flutter](H:/Projects/tsu-audit-f8b2/reports/phase-3/flutter-targeted.log) |
| Windows 25,000-row API stress | List p95 2 ms, search p95 1 ms, statistics p95 305 ms, pagination p95 46 ms, 50 cover requests with zero HTTP errors and SQLite integrity OK. The measured server working set was 93.75 MiB. This is a single fixture run and does not establish a performance baseline across deployments. [Run](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-stress.log) |
| Windows 100,000-row API stress | List p95 2.32 ms, search p95 2.22 ms, advanced statistics p95 1.53 ms, pagination p95 179.07 ms, 49 cover requests with zero HTTP errors and SQLite integrity OK. The sampled working set was 224.73 MiB. Statistics timings include application caching and the two runs had different contention. No scaling or latency improvement is inferred. [Run](H:/Projects/tsu-audit-f8b2/reports/phase-3/windows-stress-100k.log) |
| Linux three-minute service probe | 2,388 successful library, statistics and jobs requests. Across 10 samples, RSS was 72,980–79,400 KiB, open descriptors 17–19 and threads 13–16. The service shut down gracefully. This was an empty-library active probe, with no inference about multi-hour behavior or external provider traffic. [Samples](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-soak.json) |
| Linux log rotation | 2,000 disposable requests crossed the 10 MiB threshold. The active native server produced a 10,489,797-byte segment and a 1,581,306-byte successor, and then shut down cleanly. [Rotation](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-log-rotation.log) |
| Linux real disk exhaustion | The final native binary passed backup-write exhaustion on tmpfs, pre-extraction free-space rejection, recovery after injected process termination and legacy restore. [Low-space probe](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-low-space.log) |
| Android | Flutter listed Windows and Edge and reported no Android SDK or emulator source. The APK build failed at SDK discovery. Shared profile, cover and backup tests ran on Windows. The Android trust store, secure storage, real network recovery and document-provider behavior remain unverified. [Toolchain](H:/Projects/tsu-audit-f8b2/reports/phase-3/flutter-doctor.log), [emulators](H:/Projects/tsu-audit-f8b2/reports/phase-3/flutter-emulators.log), [APK build](H:/Projects/tsu-audit-f8b2/reports/phase-3/android-build.log) |
| Advisory and artifact input checks | NuGet covered four projects with no reported advisories. OSV Pub found no matches among 148 versions, with five dependencies outside the feed. Source secret heuristics passed. The actual downloaded AppImage tool and runtime matched the pinned SHA-256 digests. Native plugins and platform SDK advisory coverage remain incomplete. [Audit](H:/Projects/tsu-audit-f8b2/reports/phase-3/security/security-audit.json), [AppImage hashes](H:/Projects/tsu-audit-f8b2/reports/phase-3/appimage-pins.log) |
| Dependency drift | Pub reported 17 outdated direct dependencies during the audit. The solution-wide NuGet transitive drift command returned exit 1 with `Sequence contains no matching element`. A server-only .NET 10 direct dependency query succeeded and listed 11 updates. No dependency was upgraded. [NuGet failure](H:/Projects/tsu-audit-f8b2/reports/phase-3/nuget-drift.stderr.log), [Server drift](H:/Projects/tsu-audit-f8b2/reports/phase-3/nuget-server-drift.json) |
| Signing and downgrade checks | Ran the release signing step using disposable RSA key material and verified both fixture signatures. Fifty focused backend tests passed, including the added downgrade case, key provisioning and signature binding. A hosted signed release, interruption and rollback of its installation, and operator key custody remain unverified. [Workflow fixture](H:/Projects/tsu-audit-f8b2/reports/phase-3/ci-signature.log), [Focused tests](H:/Projects/tsu-audit-f8b2/reports/phase-3/backend-security-closure.log) |

Two upstream warnings remain visible, Serilog 4.3.0 IL2067 and FluentValidation 12.1.1 IL3050. Neither native publish introduced an application-owned warning. The nginx harness initially expected `200` for liveness, had no offline job fixture, and let an unmatched Host after SNI selection fall through to nginx's default response. The final gate expects the observable `204`, supplies one local offline row for SSE, and returns an explicit `421` from the default TLS virtual host.

Changed code is organized by boundary. Ingress and limits are in `Program.cs`, `RemoteIngressPolicy.cs`, `ApiKeyAuthMiddleware.cs`, and the media/settings endpoints. Resource work is in `ZipDirectoryBudget.cs`, `BackupArchive.cs`, `PublicHttpTransport.cs`, the image storage and proxy services, `SizeLimitedStream.cs`, and `SearchCacheService.cs`. Deployment and signing updates are in `ReleaseSignature.cs`, `UpdateService.cs`, the release workflow, `build.sh`, `Dockerfile`, Compose and `deploy/nginx`. Tests and reproducible probes are under `MediaTracker.Tests` and `scripts`.

The production library and the repository's `Databases/` directory were outside the fixtures. The disposable WSL instance was unregistered after all recorded Linux and container checks completed and its registered path was verified. Android, trusted hosted signing and updater rollback, physical desktop checks and multi-hour stability remain open. The [rollout roadmap](PRODUCTION_READINESS.md#rollout-order) preserves the earlier hardening backlog. [Fixture cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-3/linux-cleanup.log)

## Phase 3.1 — Production rollout gate closure

Tsundoku 0.9.0, `dev` at `4a458428504ca095bd5e2853e0c075562047e704` plus the current working tree, 2026-12-12. The closure uses fresh disposable application data, synthetic credentials and disposable signing or TLS keys. The earlier deployment and security findings remain in force. [Rollout assessment and matrix](PRODUCTION_READINESS.md#phase-31-rollout-gates), [reproduction commands](TESTS_AND_AUDIT_GUIDE.md#repeat-the-rollout-gates), [release signing procedure](../SECURITY.md#maintainer-provisioning-and-rollout)

### Dependency gate reconciliation

The Phase 3 solution-wide exit 1 was from `--outdated --include-transitive`. It reproduced in isolation on SDK 10.0.404. `MediaTracker.Tests` and `MediaTracker.Benchmarks` failed with `Sequence contains no matching element` from NuGet’s `UpdatePackagesWithSourceMetadata` path. The diagnostic showed registration metadata requests and cache activity before the exception. Explicitly selecting `net10.0` and nuget.org for the test project also failed. All-project direct-only drift succeeded, and the per-project transitive drift commands for Server and Generators succeeded. Full transitive drift for Tests and Benchmarks remains unavailable. [Solution drift failure](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/outdated-MediaTracker.json), [diagnostic trace](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/drift-diagnostic-MediaTracker.Tests.log), [direct-only drift](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/outdated-direct-only.json)

The restore with `NuGetAuditMode=all`, the solution’s `--vulnerable --include-transitive` query, and each individual project advisory query returned exit 0. The dependency inventory and the advisory response matched the entire solution. NuGet returned no reported advisories within the queried sources and versions. Framework counts from the inventory are listed below. Shared packages are counted per project. [Inventory](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/nuget-inventory.json), [advisories](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/vulnerable-MediaTracker.json), [.NET package-list options](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-package-list)

| NuGet project | Framework | Direct | Transitive |
| --- | --- | ---: | ---: |
| MediaTracker.Server | net10.0 | 15 | 15 |
| MediaTracker.Tests | net10.0 | 6 | 70 |
| MediaTracker.Benchmarks | net10.0 | 3 | 71 |
| MediaTracker.Generators | netstandard2.0 | 3 | 10 |

The repository security audit also passed its NuGet gate, OSV query and source secret heuristic. OSV returned no matches for 148 public hosted Pub lockfile versions. Five SDK, path or otherwise out-of-scope packages were outside that feed. Neither scan covers all native components or unknown advisories. Pub drift was informational. No packages were upgraded. [Security audit](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/security/security-audit.json)

### Signing verification

Replayed the workflow signing step locally with disposable RSA-3072 material and two ZIP fixtures. Both signatures verified independently, and digest, filename and tag substitutions were rejected. Backend tests exercise the updater’s signature and transfer failure path through its public entry point and verify that cleanup runs. The tests also exercise the key rotation and exact repository binding. The independent trust anchor and protected hosted release remain blocked by provisioning. [Signing step evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/ci-signature.log)

On Linux, a disposable fixture forced the portable handoff to fail after replacing the executable and before copying all supporting files. The current executable was **not restored**, the previous executable remained available as `.old`, and the fixture settings were preserved. The Windows and AppImage review also found no new-process readiness check to trigger rollback. Recovery for package installation is a separate open gate from Phase 1B’s verified data-restore journal. [Linux handoff evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-signing-final.log)

The Windows script regression originally asserted a Windows absolute path that Linux `Path.GetFullPath` interpreted as relative. The fixture now uses a host-native absolute path with trailing separators and verifies the normalized paths and existing batch commands on both runners. The observation records generated-script behavior and Linux portable copy behavior. A hosted Windows installation was not exercised.

### Build, runtime and storage evidence

| Verification | Result |
| --- | --- |
| Windows backend, SDK 10.0.404 | 823 deterministic Release tests passed. The two changed test files passed the format gate. The earlier focused run hit the six-second timeout in a stubbed release-metadata test during overlapping setup load. None of the assertions or timeouts were relaxed. [Final tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-backend-final.log), [format exit](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-format-rollout.exit) |
| Windows x64 NativeAOT | Reused the verified Phase 3 Release binary for unchanged application sources. Fresh storage/security, backup interruption/recovery and portable smoke passed, including HTTP shutdown and exit. [Artifact digest](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-native-sha256.log), [storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-native-storage.log), [backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-native-backup.log), [portable smoke](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-portable-smoke.log) |
| Linux x64 NativeAOT, Ubuntu 24.04 on WSL2, SDK 10.0.405 | Release publish and native library resolution succeeded. The repeat publish produced the same SHA-256. Fresh storage/security, crash recovery and real nginx TLS fixtures passed. The initial storage probe hit its ten-second deadline while Android and Linux tooling were being installed. The unchanged probe then passed. [Publish and digests](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-native-publish-final.log), [linkage](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-native-ldd.log), [storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-storage-final.log), [backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-backup-retry.log), [nginx](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-proxy-retry.log) |
| Linux focused managed tests | 42 repository tests and one isolated copy-failure observation passed. The observation confirmed the manual recovery evidence and found no automatic package rollback. [Results](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-signing-final.log) |
| Flutter 3.50.1, Dart 3.14.0 | Final analysis reported zero issues. 65 targeted architecture, remote profile, image, backup and updater tests passed. Android device checks are tracked separately. [Analyze](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/flutter-final-analyze.log), [tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/flutter-final-targeted.log) |

The NativeAOT build still exposes Serilog 4.3.0 IL2067 and FluentValidation 12.1.1 IL3050. There are no new application-owned NativeAOT warnings in the fresh publish. Phase 3’s runtime, physical-platform and dependency coverage limits remain applicable.

### Stability measurements

The repeatable workload uses 60 fixture records, one mixed read/write cycle per second, one stored cover and an offline IMDb job about every 30 seconds. Metrics separate server and client processes, managed allocation estimates from resident memory, and Windows private commitment from RSS. TLS, SDK installation and build work overlapped some runs, so these results describe stability under the recorded workload. They are unsuitable as comparative performance benchmarks. [Measurement procedure](TESTS_AND_AUDIT_GUIDE.md#stability)

The Linux server-only soak completed 1,200.001 seconds, 1,187 cycles and 7,327 requests, with 41 completed jobs and zero request errors or timeouts. Its 40 samples showed 72.7–106.2 MiB RSS, 12.6–64.5 MiB estimated managed allocations, 19–21 descriptors and 14–17 threads after the first minute. CPU rose by 26.2 seconds across the warm samples, about 2.35% of one logical CPU. Linux private commitment was unavailable. The observed WAL peaked at 4,140,632 bytes, and the sampled preview-cache and temporary directories remained empty under the local-cover workload. The log contained no SQLite busy or locked errors, SQLite integrity passed after shutdown, and the server exited zero. This short run does not establish a heap trend under long-term load. [Raw Linux samples](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-native-soak.jsonl)

The first Linux combined soak ran 1,200.001 seconds against a newly built Flutter release client and the published server. Xvfb showed a Tsundoku window, the client loaded the server’s navigation settings, and the fixture injected 36 keyboard search sequences. The driver completed 7,403 requests and observed 41 completed jobs with zero errors or timeouts, SQLite integrity OK and server exit zero. The driver count excludes the separate Flutter traffic. After the first minute, server RSS ranged from 88.1–137.3 MiB and Flutter RSS from 473.6–528.8 MiB. Server descriptors ranged from 25–32 and Flutter from 24–29. Warm-window CPU averaged 2.1% and 28.3% of one logical CPU respectively. The Flutter window used Xvfb software rendering. Late server managed allocation estimates fell from 77.0 to 38.9 MiB between consecutive samples. [Combined samples](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-combined.jsonl), [window and keyboard evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-combined-driver.log)

The Linux combined repeat completed 2,700.001 seconds, 2,698 workload cycles, 16,566 driver requests and 91 completed jobs. It recorded zero request errors, timeouts and SQLite busy or locked log lines, passed SQLite integrity and exited the server with code zero. Across 90 samples, excluding the first minute from the resource ranges, server RSS was 87.9–145.5 MiB and client RSS 449.2–521.8 MiB. Their warm-window CPU averaged 2.0% and 36.8% of one logical CPU. Server descriptor counts ranged from 24–33 and client descriptors from 24–29. Median server RSS rose from 110.8 to 133.5 MiB across the early and late warm cohorts. Two late proportional resident samples were 132.8 and 131.4 MiB. The measurements show a higher resident band after warm-up and do not establish unbounded growth. [Raw repeat samples](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-combined-repeat.jsonl), [repeat UI workload](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-combined-repeat-driver.log), [proportional resident snapshots](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-combined-smaps.log)

The Windows server-only soak completed 7,200.001 seconds, 7,190 cycles, 43,925 driver requests and 241 completed jobs. It recorded zero request errors, timeouts and SQLite busy or locked log lines. SQLite integrity passed after HTTP shutdown and the process exited zero. Across 120 samples, excluding the first minute from the resource ranges, working set ranged from 33.5–114.6 MiB, private commit from 40.2–118.3 MiB and estimated managed allocations from 11.7–82.5 MiB. It averaged 1.25% of one logical CPU across the warm samples, with 282–323 handles and 9–14 threads. The sampled WAL reached 4,152,992 bytes. The local-cover workload left the sampled preview-cache and temporary directories empty.

The first and last 15-minute warm cohorts had median working sets of 58.6 and 92.1 MiB, median private commits of 62.6 and 95.7 MiB, and median handle counts of 291 and 292. Managed estimates fell after collections during the run, but their median also rose across those cohorts. Resource usage under this fixture does not establish a leak or bound long-term production memory. Windows desktop-client soak and live provider or preview-cache churn remain separate workload gaps. The Windows and Linux test fixtures were removed, including the registered disposable WSL distribution. [Raw Windows samples](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/windows-native-soak.jsonl), [measurement summary](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/soak-measurement-summary.json), [Linux cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/linux-fixture-cleanup.log)

### Android build investigation

The Windows runner provisioned an isolated Android SDK, Temurin JDK 17.0.21.1+2, API 36 compile platform and build tools, NDK 28.2.13676358, and API 36 and API 33 Google APIs x86_64 emulators with Windows Hypervisor Platform acceleration. Both virtual devices reached Android boot completion. The initial SDK command accepted legacy package identifiers without installing all requested components. Retrying with the installed command-line tools’ slash form installed the required packages. [SDK installation](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-sdk-corrected.log), [emulator evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-emulator-ready.log)

| Release build step | Confirmed cause and correction |
| --- | --- |
| Kotlin incremental compile | The compiler reported duplicate incremental storage registration for `desktop_drop` and `device_info_plus`, even with the Pub cache on the checkout drive. The disposable Gradle configuration used non-incremental compilation to isolate that failure and advance the build. [Stack trace](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-kotlin-diagnostic.log), [Kotlin compilation options](https://kotlinlang.org/docs/gradle-compilation-and-caches.html) |
| Java plugin registration | `file_picker` 11.0.3 skips its Kotlin plugin on AGP 9. With legacy mode required by other plugins, that left `FilePickerPlugin` missing from the release classpath. The root Android Gradle build applies the already selected Kotlin plugin to that module in legacy mode and uses JVM target 17. The plugin class was emitted in the retry. [Before](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-release-nonincremental-build.log), [upstream issue](https://github.com/vicajilau/flutter_file_picker/issues/2200) |
| Android library metadata | The pinned `super_native_extensions` and `irondash_engine_context` modules declare API 31. The root build aligns these modules to the Flutter app’s compile SDK before Android variants are created. Both modules passed the AAR metadata checks. [Before](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-release-filepicker-build.log), [after](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-plugin-sdk-check.log) |
| CargoKit release task | The native plugin scripts invoke `Project.exec`, which Gradle 9 removed. The root build supplies the supported `ExecOperations` service to the two legacy modules through their existing call shape. [Failure](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-release-aligned-sdk.log), [upstream issue](https://github.com/superlistapp/super_native_extensions/issues/565) |
| Application launch | The first built APK installed successfully but Android reported `ClassNotFoundException` for the manifest’s `.MainActivity`. The repository supplies no such subclass. The manifest now names Flutter’s bundled activity. The release APK opened the connection screen. [First launch failure](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-app-first-launch-logcat.log), [corrected launch](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-apk-launch-final.log) |

After the Gradle and launcher corrections, the clean Release build also passed with standard incremental compilation enabled. CargoKit built from source with the runner’s stable rustc 1.100.1 and `x86_64-linux-android` target. The APK’s SHA-256 was `b57acfec8a711998aae3e2f7a2b1399efd58cb0cf6692aaffacb762e382530fb`. `apksigner` verified the APK, and the API 33 emulator accepted the reinstall. The application’s fixture build uses a debug signing certificate. A production Android package and a physical-device run are unverified. [Clean build](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-release-standard.log), [Rust toolchain](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-rust-toolchain.log), [signature](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-apk-standard-integrity.log), [device install](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-standard-reinstall.log)

| Android API 33 emulator check | Observed result |
| --- | --- |
| TLS certificate and remote HTTP | The app failed connection to the untrusted fixture issuer. The same endpoint connected after provisioning the test CA into the disposable emulator’s system trust store. The app refused a token for the remote HTTP profile and the fixture observed zero HTTP requests during that test. [Untrusted UI](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-untrusted.xml), [CA fingerprint](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-fixture-ca-provision.log), [HTTP negative result](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-remote-http-evidence.log), [Android emulator tooling](https://developer.android.com/studio/run/emulator-commandline) |
| Profiles and credential storage | Administrator and scoped profiles used distinct HTTPS origins on the disposable server. Both switch actions persisted the selected profile. The profile SharedPreferences and raw FlutterSecureStorage files contained neither plaintext synthetic token. Relaunch reused stored credentials, and the scoped profile’s request for administrator-only auth policy returned 403. [Profiles](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-profile-switch-evidence.log), [storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-secure-storage-evidence.log), [server HTTP evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-native-server.log) |
| Revocation, connection recovery and lifecycle | Removing the scoped fixture tunnel showed the connection picker. Restoring it and relaunching recovered the session. Revocation returned HTTP 204 and subsequent device requests for server settings returned 401. The saved administrator profile connected again. The launcher moved to the foreground on Home, and reopening Tsundoku resumed the same PID. [Offline UI](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-offline.xml), [restored UI](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-restored-transport.xml), [revoked UI](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-revoked.xml), [lifecycle](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-lifecycle-evidence.log) |
| Cover requests | The app displayed the stored cover and the fixture logged the authorized same-origin thumbnail request returning 200. A legacy private foreign cover displayed its fallback and made no request to the foreign fixture origin. A reachable public third-party image origin remains outside this device run. The shared regression suite covers unrelated-origin header construction. [Device library](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-relaunch.xml), [credential presence only](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-origin-observations.jsonl) |
| Android document provider backup and restore | The Downloads provider saved the backup ZIP. All four manifest sizes and hashes, SQLite integrity and both expected fixture titles passed. Canceling a second save created no additional file. The Android open-document flow uploaded the ZIP and received HTTP 202. The published NativeAOT server booted from a disposable copy of that staged generation, removed the post-stage marker record, preserved the two archived rows and returned HTTP 200. Android reopened the restored library and both server processes exited zero. [Archive verification](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-backup-archive-check.log), [cancellation](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-backup-cancel-evidence.log), [restart](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-restore-restart-verified.txt), [device after restore](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-after-restore-evidence.log) |

Both AVDs and their test app data were removed through the isolated SDK home. The private ADB daemon and Gradle daemon were stopped, and disposable TLS private files were removed. The APKs, synthetic backup, diagnostics and public fixture certificate remain in the evidence directory. [Android fixture cleanup](H:/Projects/tsu-audit-f8b2/reports/phase-3.1/android-cleanup.log)

### Phase 3.1 changed files

| File | Change |
| --- | --- |
| [`scripts/verify_soak.py`](../scripts/verify_soak.py) | Disposable NativeAOT workload, JSONL resource sampling, optional desktop client process and verified shutdown. |
| [`MediaTracker.Tests/UpdateServiceTests.cs`](../MediaTracker.Tests/UpdateServiceTests.cs) and [`MediaTracker.Tests/TrustBoundaryTests.cs`](../MediaTracker.Tests/TrustBoundaryTests.cs) | Public update entry-point transfer and verification failures, staging cleanup, trust-anchor rotation, repository binding and cross-platform normalization of the Windows batch fixture. |
| [`tsundoku-flutter/android/build.gradle.kts`](../tsundoku-flutter/android/build.gradle.kts) and [`AndroidManifest.xml`](../tsundoku-flutter/android/app/src/main/AndroidManifest.xml) | Scoped build compatibility for the pinned plugins and the Android Flutter launcher registration. |
| [`SECURITY.md`](../SECURITY.md), [`PRODUCTION_READINESS.md`](PRODUCTION_READINESS.md), [`TESTS_AND_AUDIT_GUIDE.md`](TESTS_AND_AUDIT_GUIDE.md), [`REMOTE_DEPLOYMENT.md`](REMOTE_DEPLOYMENT.md) and this report | Signing key custody and rollout, cross-platform verification matrix, reproduce commands, and measured evidence. |

### Remaining rollout work

| Priority | Disposition |
| --- | --- |
| P1 | Keep self-update disabled. Design a recoverable package switch with readiness acknowledgement for Windows portable, Linux portable and AppImage. Rehearse interrupted install and failed startup with verified prior artifacts before using a production signer. |
| P1 | The maintainer must provision and verify the protected signing environment, independent trust anchor and hosted rehearsal. Complete Android production APK signing, distribution and verification on the intended physical device ABI. |
| P2 | Repeat longer stability measurements with representative libraries, public-source fixtures and preview-cache churn, and active Windows desktop in a disposable OS account. The current provider-related job is an offline reindex. The Android device run exercised a private foreign cover rejection. |
| P2 | Track NuGet’s transitive drift enumeration bug separately from advisories. Replace the scoped Android compatibility code when the pinned dependencies can move to verified AGP-compatible releases. Keep the two upstream NativeAOT warnings visible. |
| P3 | Continue the earlier physical desktop, log and storage-budget, provider and operational follow-ups in the [Phase 3 roadmap](PRODUCTION_READINESS.md#rollout-order) and the [security backlog](SECURITY_ASSESSMENT.md#remaining-work). |

## Phase 3.2 — Installer recovery, Android release closure and update reliability

The verifier used the `dev` baseline at `4a458428504ca095bd5e2853e0c075562047e704` with the engineering worktree changes overlaid. Windows used .NET SDK 10.0.404. Linux used the x64 .NET 10.0.405 SDK in a disposable Ubuntu 24.04 WSL2 distribution. Android used Flutter 3.50.1, Gradle 9.5.0, JDK 17 and a disposable Android 13 x86_64 emulator. All exercise data were isolated. [Raw Phase 3.2 evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.2)

### Portable recovery

The exact Phase 3.1 Linux fixture blocked creation of `ui/` with an existing file. The old copy routine moved the previous launcher to `Tsundoku.old`, installed the candidate, then threw while copying the UI. The fixture found the candidate still at the normal path, the previous executable at `.old` and settings unchanged. There was no rollback path. The current staging regression rejects the conflicting UI path before modifying package files. [Original replay](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/linux-rollback-repro.log)

After signature and archive validation, the portable worker stages incoming files and retained originals with SHA-256 digests in an installation-local journal. It waits for the initiating server, publishes a durable `installing` marker, then renames files individually on the installation filesystem. It puts the launcher in place last. Startup binds the server and records readiness. For a requested desktop launch with the packaged UI present, readiness also checks the launched window process. The worker records commitment before allowing normal startup to continue. Earlier failure restores previous files and restarts the previous launcher. A later startup can replay an interrupted restore, recognizing any file that is already back at its recorded digest. Windows uses a retained worker executable. Linux flushes journal and rename directories. The previous database, media and configuration stay on their selected storage paths. Pre-update backup and Phase 1B restore mechanisms remain available for storage recovery.

A fresh Flutter Linux Release bundle ran under Xvfb in the separate WSL2 user and keyring environment. The runner needed `libmpv-dev` and `build-essential` for the desktop build. The healthy update opened a visible window, made Flutter API requests and shut down cleanly. A replacement UI launcher that exited during startup triggered rollback. The original bundle opened a window, preserved the saved connection and shut down cleanly. The Windows native fixture exercised headless startup and rollback. Physical Linux and a graphical Windows handoff were outside this run. [Linux desktop build](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/linux-desktop-build-cxx.log), [Xvfb handoff](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/linux-desktop-package-verified.log)

The native probe stages an explicit journal fixture and runs real published workers and servers. Signature and transfer regressions run separately through the managed updater service. The probe verifies fixture SQLite rows, media files, settings, connections and storage selection across a healthy installation and a failed candidate. Its checking of the window path is limited to startup liveness in the implementation. The artifact matrix below identifies the exercised launch modes.

| Fault boundary | Verification evidence |
| --- | --- |
| Invalid signature, modified archive, interrupted transfer, unsigned discovery and downgrade | Managed updater and trust regression suite exercises signed-message binding, transfer failure, staging cleanup and denial before package mutation. |
| Process termination during download, extraction and journal preparation | A Linux subprocess adapter invoked the production transfer, extraction and preparation methods. SIGKILL interrupted each in progress. The original executable and data survived. The published NativeAOT process cleaned the incomplete package preparation on restart. |
| Insufficient disk space | Real `ENOSPC` from a dedicated 2 MiB Linux tmpfs during package preparation. The original executable survived and no pending journal was published. |
| Cross-filesystem rename | A Linux tmpfs mounted at a package library destination produced `EXDEV`. The worker left the old library and launcher intact and restarted the previous server. |
| Abandoned published stage, tampered stage and failed candidate startup | Published Windows x64 and Linux x64 workers rejected or recovered each case and started the expected server. |
| Supporting file replacement | Killed the published worker after observing the first installed file change and before the launcher rename. Restart restored preserved files on Windows and Linux. |
| Executable replacement | Killed the published worker after observing the disappearance of the staged launcher and before commitment. A retained launcher ran recovery, then the active server restarted. The probe also exercises a seeded restart with an unlaunchable candidate. |
| Rollback failure and restart | Removed one retained library from its expected location in a fixture. Recovery reported failure and retained the journal. Putting the file back and starting a new process completed rollback. |
| Repeated kills during rollback | Two real kills after observing restoration of supporting files, followed by a third startup that completed recovery on Windows and Linux. A larger 1,600-file Ubuntu WSL2 stress case exceeded the 100-second harness deadline while blocked in Linux filesystem commits. The completed cross-platform fixture used 150 supporting files. |

[Windows native recovery](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/package-windows-durable.log), [Linux native recovery](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/package-linux-durable.log), [Linux pre-install fault log](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/update-preinstall.log), [Cross-filesystem fault](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/update-cross-fs.log), [Fault fixture driver](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/verify-update-preinstall.py), [Recovery runbook](TESTS_AND_AUDIT_GUIDE.md#portable-package-recovery)

### Android covers and release signing

The exact-origin checks already scoped the initial cover request. Flutter's ordinary `NetworkImage` followed redirects and used a decoded cache key that did not distinguish authorization headers. Authenticated covers now reject redirects and key cached pixels by URL and credential headers. The ordinary no-token loader remains available for anonymous covers. The client continues routing foreign URLs through Tsundoku's image proxy, which generates its own outbound request and validates redirects.

On the API 33 emulator, the final fixture APK displayed a public HTTPS PNG and an HTTP PNG routed through the selected HTTPS Tsundoku origin. A public HTTPS redirect returned a JPEG. The invalid-certificate public endpoint produced a 502 and a cover fallback. The disposable reverse proxy supplied foreign URLs in fixture media DTOs to exercise the shared image widget. Genuine library cover ingestion still uses its existing local cover contract. After the first origin went offline, the emulator connected to a second saved profile and fetched the same public images through the new origin. This exercised client cache separation. The second profile sent credentials to its own server for an image that responded with a redirect. The controlled foreign listener recorded zero requests. The Flutter origin and redirect regressions cover lookalike names and same-URL cache key separation with different credentials. The public image origin is a third-party test service, and its incoming request logs were unavailable.

The Release APK used a disposable RSA PKCS12 key. `apksigner` verified the APK and its signer fingerprint matched the separately exported DER certificate. The x86_64 emulator installed and launched that build. The maintainer procedure covers private custody, protected CI, certificate verification and rotation. A production signer, release distribution and a physical Android device remain outside this run. [Device covers](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/android-device-connected.png), [HTTP observations](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/android-image-delivery.jsonl), [APK signature and digest](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/android-final-signature.log), [Signing procedure](../SECURITY.md#android-release-signing)

The second profile received 401 after the disposable token expiry was moved into the past. Restoring its fixture expiration made the saved profile connect again. Revocation then returned 204 and fresh emulator requests for server settings returned 401. The endpoint isolation regression sent an inbound synthetic bearer token, API key and cookie to the image-proxy route and verified that none reached the outgoing image request. Both platforms passed this regression. The emulator and private ADB server were stopped and the synthetic private signing and TLS files were removed. [Origin observations](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/android-origin-observations.jsonl), [Token checks](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/android-expiry-revocation.log), [Windows egress regression](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-windows-cover.log), [Linux egress regression](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-linux-cover.log)

### Dependency drift and regression verification

On .NET SDK 10.0.404, the SDK's stable `--outdated --include-transitive` path reproduced exit 1 in NuGet's `UpdatePackagesWithSourceMetadata` enumeration. An inventory run, the four-project advisory run and the prerelease-inclusive drift command returned exit zero. The drift scanner now reuses the SDK's resolved graph with no restore and queries listed stable versions separately. It covered all four solution projects, 194 project/framework dependency entries and 105 distinct package IDs. The public feed provided version data for all IDs. It identified 163 entries with possible newer stable versions. The combined audit returned exit zero with no reported NuGet or Pub advisory within the queried scope. The dependency updates are informational, and unavailable metadata is an error. [Original SDK failure](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/nuget-drift-before.log), [Drift results](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/nuget-drift-after.json), [Combined dependency and secret scan](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/security-combined/security-audit.json)

| Verification | Result |
| --- | --- |
| Windows backend Release | 829 passed, zero skipped, including the final egress regression. |
| Linux backend Release | 829 passed, zero skipped, with disposable memory-backed managed test fixtures. The 46 updater and trust tests, image-proxy egress test and published NativeAOT probes also passed separately with disk-backed fixtures. |
| Windows and Linux NativeAOT publish | Passed. Existing upstream IL2067 (Serilog) and IL3050 (FluentValidation) remain visible. No application-owned AOT warnings in these publishes. |
| Windows and Linux NativeAOT storage and backup probes | Passed the stats, API security, storage, crash-safe backup and restart recovery probes. |
| Flutter and audit tooling | Analyzer reported zero issues. 42 targeted Flutter and architecture tests and 8 audit-tooling tests passed. Changed-file Dart and .NET formatting gates passed. |

[Windows tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-windows-durable.log), [Linux full tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-linux-ram.log), [Linux targeted tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-linux-targeted.log), [Windows publish](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/windows-native-durable.log), [Linux publish](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/linux-native-durable.log), [Windows storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/storage-windows-durable.log), [Windows backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backup-windows-durable.log), [Linux storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/storage-linux-durable.log), [Linux backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backup-linux-durable.log), [Flutter tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/flutter-final-tests.log), [Audit tests](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/audit-tooling-tests.log)

The first diagnostic full Linux test run stopped after 140 passing tests when its 100-second diagnostic watchdog terminated the 5,000-record SQLite fixture during toolchain provisioning. The fixture passed independently in 29.24 seconds, measured from test-runner start. This is a contention observation from the validation environment. [Interrupted full run](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-linux-detailed.log), [Isolated fixture](H:/Projects/tsu-audit-f8b2/reports/phase-3.2/backend-linux-large-fixture.log)

### Changed files and remaining rollout gates

| Files | Phase 3.2 change |
| --- | --- |
| `PackageUpdateTransaction.cs`, `UpdateService.cs`, `Program.cs`, `AppJsonSerializerContext.cs` | Portable transaction, startup handshake, host handoff and source-generated journal format. |
| `PackageUpdateTransactionTests.cs`, `SearchCacheServiceTests.cs`, `scripts/verify_package_update.py` | Path collision and preservation checks, image-proxy request isolation and published worker and restart faults. |
| `tsundoku_image.dart`, `tsundoku_image_test.dart`, `server_connections_test.dart` | Authenticated-cover redirect denial, cache partition and origin regressions. |
| `android/app/build.gradle.kts`, `SECURITY.md` | Explicit keystore and local fixture signing, verification and key-custody procedure. |
| `scripts/security_audit.dart`, `scripts/test_audit_tooling.py` | Solution-wide resolved dependency drift checks and incomplete-result regressions. |
| `docs/AUDIT_REPORT.md`, `docs/PRODUCTION_READINESS.md`, `docs/TESTS_AND_AUDIT_GUIDE.md` | Evidence, platform scopes and operator recovery procedure. |

Keep desktop in-app installation disabled by default. **P1** covers protected release signing and a hosted signed rehearsal with graphical startup and rollback, AppImage rollback, and Android distribution signing and physical-device verification. **P2** covers the large-package recovery time observed under WSL2, additional filesystem types, upstream AOT warnings and representative long-running provider and desktop workload measurements. SIGKILL and process restart exercise persistence across process failure. Physical power loss, actual failing storage devices, and rollback across incompatible future database migrations remain unverified. A killed pre-install run can leave an inert download or extraction directory in the OS temporary location.

## Phase 3.3 — Parallel desktop update handoff validation

The work started from `dev` at `4a458428504ca095bd5e2853e0c075562047e704` and included the
existing Phase 3.2 worktree changes. A temporary Git index produced the shared snapshot
`374a5ee9` without changing the user’s index. Agent A owned the Windows graphical handoff in
`H:/Projects/tsu33-windows`. Agent B owned the Linux AppImage handoff in
`H:/Projects/tsu33-linux` and ran it in a dedicated WSL2 distro. Both agents ran concurrently
with separate sources, output directories, temporary data, and signing fixtures. The main agent
owned the release workflow, common update contracts and integration in `H:/Projects/tsu33-integration`.
The Windows ordinary-restart follow-up ran in the additional `H:/Projects/tsu33-windows-recovery`
worktree. Shared journal conflicts were resolved in the integration worktree, preserving the
common signature and failure reporting contracts. [Baseline status](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/baseline-status.txt),
[Windows work package](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/WINDOWS_WORK_PACKAGE.md),
[Linux work package](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/WORK_PACKAGE_B.md)

### Confirmed failure boundaries

- The Windows worker approved a client that survived a one-second check. The Flutter runner
  did not have to show a window. A signed graphical rehearsal also found that the old server
  exited zero while the old Flutter child was force-terminated after its close event.
  [Initial Windows handoff](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/desktop-handoff/windows-desktop.log)
- A valid but uncommitted Windows launcher remained executable after a killed worker. Ordinary
  startup attempted to replace its own mapped executable and failed with Win32 error 5. The
  retained worker restored the previous hashes and restarted the isolated API when invoked
  explicitly. Ordinary startup now verifies a separate copy of the running candidate and
  hands recovery to it. Recovery waits for the exact caller to exit, restores the old files
  and restarts the previous launcher. The source process's working directory stays with its
  arguments so a relative library path keeps its original meaning.
  [Original Windows startup failure](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/ordinary-recovery-probe.log),
  [Ordinary Windows restart recovery](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/v3-windows-ordinary-recovery.log),
  [Relative library path before](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows-relative-directory-before-retry.log),
  [Relative library path after](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/v4-windows-relative-recovery.log)
- A signed Windows desktop ZIP could omit its Flutter runner and inherit the installed one.
  Portable preparation now requires the SQLite runtime and core Flutter files if installed.
  A trial also checks that the image contains a package-local Flutter runner if the installed
  version contained one. That package check runs before opening library storage.
- The old AppImage shell sequence moved the downloaded file over the installation, launched it
  and deleted its work directory. The cross-filesystem replay with a real Type 2 image left the
  failing candidate installed and no previous image, while the fixture settings survived.
  [Legacy AppImage replay](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/legacy-appimage-copy.log)
- With the new AppImage journal, the first signed Linux handoff stopped while waiting for an
  exited launcher whose parent retained its process entry. Linux now checks the exact process
  start identity and terminal process states before replacement. The extraction runtime also
  has to finish its cleanup before the worker continues. [Type 2 AppImage runtime](https://github.com/AppImage/type2-runtime), [AppImage extraction mode](https://docs.appimage.org/user-guide/troubleshooting/fuse.html)
- Linux also accepted a live Flutter process without a window. A graphical trial now waits
  for GTK to map the first Flutter frame. The launched child writes its PID to a one-time path
  under the package journal. Headless startup continues to verify the API bind.
- The signed release tag was checked before staging, but the running candidate did not have
  to report that version. The startup guard now matches the application version to the
  verified stable tag before it opens library storage. The Windows native fixture exercised
  acceptance and rollback on a mismatched version. [Native journal probe](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/shared-windows-journal.log)
- An interrupted updater could leave partial downloads or extracts in temporary storage.
  Downloads now use a leased directory under the resolved data directory. Startup only
  removes owned, abandoned scratch. An independent native Windows run launched a signed
  transfer, killed the process while receiving bytes, and restarted with the scratch gone
  and the database, media and configuration intact.
  [Transfer crash evidence](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/transfer-windows-restart.log)

### Shared release changes

The release workflow now uploads the built AppImage and includes it in the existing detached
signature step. The signed message format and the requirement for an independently provisioned
public key stay in force. An older installation must cross to the new handoff through a trusted
manual install before opting in. Neither production signing nor automatic installation was
enabled in this phase.

Windows checks the visible top-level window of the tracked Flutter child during trial startup.
Before a Windows package worker starts, the old Flutter child flushes pending progress writes
and closes through the managed platform path. A close timeout cancels the prepared operation
and keeps the old installation running. AppImage replacement transacts the whole image on the
installation filesystem, preserving its owner, group, and executable mode. Each signed
extract-and-run launch uses a fresh private runtime directory to prevent reuse of extracted files
from an earlier attempt. The previous application bytes remain available until startup is approved.
The first GTK rehearsal exposed a Unix socket path longer than Linux accepts because the
private extraction path reached the managed server as `TMPDIR`. The Type 2 runtime now uses
the private cache and `AppRun` restores the inherited temporary location before launching the
server. This keeps local activation and application temporary files on their normal path.
The final signed AppImage extraction rehearsal verified a private cache path longer than
108 bytes, the original managed `TMPDIR`, a live activation socket and the visible GTK window.
Failed startup restored both the previous window and socket. The final FUSE smoke also passed
signed installation and failed-start rollback. [Final AppImage rehearsal](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/v5-activation.log)

### Desktop fault evidence

| Check | Windows x64 | Linux x64 AppImage |
| --- | --- | --- |
| Signed desktop handoff | **PASS** on a private Win32 desktop. The 20-case signed matrix verified that the old server and Flutter both exited zero with `exit_all` configured. The candidate mapped a real window and served the fixture API. | **PASS** across eight cases using GTK/Xvfb and a dedicated Secret Service session. FUSE and extraction each passed successful startup, failed Flutter startup, missing Flutter and a living Flutter process that never mapped a window. |
| Invalid signature, modified asset, wrong tag and asset, downgrade | **PASS** through the production update endpoint with synthetic signed fixtures. The existing GUI and server stayed active. | **PASS** through the production update endpoint with synthetic signed fixtures. Existing image and library were preserved. |
| Interrupted download or extraction | **PASS** for real server termination during both stages. Restart cleaned the owned transfer directory before another update could proceed. | **PASS** for process termination during download and candidate runtime extraction, followed by restart or restoration. |
| Locked executable, Flutter runner or SQLite library | **PASS** with NTFS handles. The previous package and its GUI were restored, and the worker reported the failure. | The AppImage is one filesystem replacement. **PASS** for a signed image with its required native library removed, and for replacement interruption before and after the image rename. |
| Installation across filesystems and low disk space | **BLOCKED** for a real full-volume scenario. The validation token is non-admin and has no dedicated quota-limited volume. | **PASS** for tmpfs-to-ext4 transfer and actual `ENOSPC` on a separate 32 MiB installation volume. The original executable and library remained usable. |
| Failed startup and repeated rollback interruption | **PASS** for server launch failure, failed Flutter startup and an alive Flutter process without a visible window. A separate signed case killed the worker after candidate API startup, then restored the previous real desktop through ordinary launch. The journal suite also killed recovery twice while different files were being restored. | **PASS** for failed candidate startup in both modes. Actual process kills cover staging, image replacement and repeated interruption before and after rollback renames. A fresh launch then verifies the previous image. |
| Data and configuration preservation | **PASS** for library API, media bytes, database/profile location and the active close preference in the graphical fixtures. | **PASS** for the database fixture, media bytes, settings, connections, permissions and owner in the AppImage fixtures. |

[Windows managed close and rejection](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/managed-graphical-handoff/windows-desktop.log), [Windows signed matrix](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/managed-v2-graphical-matrix/windows-desktop.log), [Windows signed interruption and fresh launch](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/managed-v3-graphical-restart/windows-desktop.log), [Windows disk capability](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/windows-disk-capability.txt), [Linux extraction cases](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/package-extract-fixed.log), [Linux FUSE and clean shutdown](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/package-fuse-cleanup.log), [Linux process interruption](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/package-rename-fault.log)

### Changed files

| Area | Paths |
| --- | --- |
| Release | `.github/workflows/release.yml`, `build.sh`, `Common/Utilities/AppVersion.cs` |
| Package and transfer contracts | `Features/System/Updates/PackageUpdateTransaction.cs`, `PackageUpdateTransaction.AppImage.cs`, `PackageUpdateTransaction.Windows.cs`, `UpdateService.cs`, `UpdateTransferWorkspace.cs` |
| Desktop entry points | `Program.cs`, `Infrastructure/Desktop/BrowserLauncher.cs`, `tsundoku-flutter/linux/runner/my_application.cc`, `tsundoku-flutter/lib/app/app.dart`, `tsundoku-flutter/lib/shared/platform/windows_update_close*.dart` |
| Regression tests | `MediaTracker.Tests/PackageUpdateTransactionTests.cs`, `AppImagePackageUpdateTests.cs`, `UpdateServiceTests.cs`, `UpdateTransferWorkspaceTests.cs`, `tsundoku-flutter/test/shared/platform/windows_update_close_test.dart` |
| Executable fixtures and runbook | `scripts/verify_windows_update.py`, `verify_appimage_update.py`, `verify_package_update.py`, `prepare_signed_desktop_fixture.py`, `scripts/fixtures/Phase33ReleaseFixture.cs`, `AppImageRenameFault.c`, `docs/AUDIT_REPORT.md`, `docs/PRODUCTION_READINESS.md`, `docs/TESTS_AND_AUDIT_GUIDE.md` |

Server paths in the table are relative to `MediaTracker.Server/`. The retained package journal manages
application files. The Phase 1B restore journal continues to manage library recovery.

### Build environment and verification boundaries

- Windows 11 Pro x64 build 26300 used .NET SDK 10.0.404. Linux used Ubuntu 24.04 x64 on
  WSL2 kernel 6.18.58.1 and SDK 10.0.405. The Windows Dart SDK was 3.14.0. The Linux GUI
  fixture was built with Flutter 3.50.1. FUSE and extraction mode used real AppImage runtimes.
  The Linux GUI tests exercised GTK under Xvfb and an isolated Secret Service session.
- The first managed verification of the new missing-runtime assertion selected a data directory
  that surrounded the fixture installation. Both runtimes correctly stopped on the existing
  overlap rule. A separate sibling data fixture allowed the regression to reach the intended
  missing-component check. The assertions were preserved.
  [Initial Windows regression result](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v2-windows-tests.log),
  [Initial Linux regression result](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux-orchestrator-managed.log)
- The Windows package smoke passed with the schema produced by the Release JIT export step
  that `build.sh` uses. Direct export from the NativeAOT fixture returned a missing
  `IFormFile` schema metadata error. That diagnostic is outside the packaged server startup
  path and remains open under the API tooling backlog.
  [Schema diagnostic](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows-openapi-fixture-stderr.log),
  [Windows package smoke](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v3-windows-smoke.log)
- The AppImage harness initially failed during teardown while the Type 2 runtime still held
  its FUSE mount. The harness now waits for removal of its exact fixture mount. A separate
  test fixture initially missed the NativeAOT `rename` call, so its subprocess never reached
  the interruption point. The corrected test fixture reproduced the actual replacement and
  rollback interruptions. [Initial FUSE teardown](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/package-fuse-fixed.log),
  [Corrected fault run](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/package-rename-fault.log)
- The first integrated Linux journal run observed a healthy API before `Program` published
  `server-instance.json`. The recovery harness now waits for both observations. The same
  package and library assertions remain in place. [First run](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v3-linux-package.log),
  [Corrected run](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-linux-journal.log)
- The backup and restore checks use disposable databases and media. FUSE mode, NTFS handle
  locks and repeated process termination were exercised directly. Physical power loss,
  conventional Linux desktop installs, native Wayland, a real hosted release and production
  key provisioning remain outside the observed results. Package rollback has no evidence
  across a future incompatible schema migration. If an interrupted installation leaves a
  launcher that cannot reach managed startup, use the independent retained worker in the
  [recovery runbook](TESTS_AND_AUDIT_GUIDE.md#portable-package-recovery).
- Forced termination and runtime exit can leave a private AppImage scratch directory that
  recovery cannot yet prove inactive. Later launches use a fresh directory. The cleanup
  checks preserve any directory that may still serve descendants of the AppImage runtime.
  [Process tree exit behavior](https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.process.kill?view=net-10.0)
- One initial Windows harness scratch directory remains in the OS temporary location, outside
  all worktrees. Automatic approval review rejected its removal. Later passing fixtures cleaned
  their own runtime and transfer files. [Windows work-package report](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/WINDOWS_WORK_PACKAGE.md)

| Verification | Result |
| --- | --- |
| Windows backend Release | **PASS** with 837 tests and two Linux-only skips. |
| Windows published artifacts | **PASS** for NativeAOT, 12 journal cases, assembled desktop smoke, storage and interrupted backup/restore. Real signed graphical handoff and signed candidate interruption also passed on the final Windows artifact. |
| Linux backend Release | **PASS** with 839 tests on the integrated updater and disposable memory-backed test fixtures. The subsequent AppImage temp-path correction was validated with published artifacts. |
| Linux published artifacts | **PASS** for NativeAOT, 10 portable journal cases, isolated storage/security and interrupted backup/restore, 19 signed headless AppImage cases and eight signed graphical AppImage cases. |
| Flutter static analysis and affected tests | **PASS** with zero analyzer issues, two Windows watcher tests, and all 12 architecture guards. Scoped Dart/.NET formatting and Python syntax checks passed. |
| Full Flutter suite | **FAIL** with 1,442 passed, one skipped and three existing golden differences. The same failing PNGs and all generated difference images were byte-identical on the pre-change snapshot. The golden files are unchanged. |

[Windows backend](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-windows-tests.log),
[Windows NativeAOT/rollback](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-windows-journal.log),
[Windows final graphical run](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/windows/managed-v4-graphical-retry/windows-desktop.log),
[Windows storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-windows-storage.log),
[Windows backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-windows-backup.log),
[Windows smoke](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-windows-smoke.log),
[Linux backend](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v4-linux-tests.log),
[Linux storage](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v5-linux-storage.log),
[Linux backup](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v5-linux-backup.log),
[Linux native journal](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v5-linux-package.log),
[Final Linux NativeAOT publish](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/v5-linux-native-publish.log),
[Linux signed headless matrix](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/integrated-headless-retry.log),
[Linux signed graphical reboot and rollback](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/linux/integrated-graphical.log),
[Flutter analysis and watcher](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/final-flutter.log),
[Flutter full suite](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/phase33-flutter-suite.log),
[Pre-change golden reproduction](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/flutter-baseline-goldens.log),
[Golden image hashes](H:/Projects/tsu-audit-f8b2/reports/phase-3.3/flutter-golden-sha256.csv)

The three reproductions were `media_detail_view.png` (102,292 pixels),
`09_settings_import.png` (537,248 pixels) and `10_media_detail_view.png` (756 pixels).
The release publishes retained the existing Serilog IL2067 and FluentValidation IL3050
warnings. No application-owned AOT warnings were observed on either platform.

## Phase 4.1 — Core safety and engineering integrity

The audit started from `dev` at `4a458428504ca095bd5e2853e0c075562047e704`.
The working tree contained prior phase changes. Snapshot `4981e14d675e7d1e3e32a73bd31b2a01e3887f7e`
matched the contents of all 1,190 in-scope paths in that tree. Three concurrent agents worked
in separate detached Git worktrees. Integration and the before-fix controls ran in additional
worktrees. All database and media fixtures were disposable. The native checks used Windows x64
with .NET SDK 10.0.404 and Ubuntu 24.04 x64 under WSL2 with SDK 10.0.405. The Windows
client checks used Flutter 3.50.1. Raw results are under `H:/Projects/tsu41-evidence`.

| Finding | Before | Change |
| --- | --- | --- |
| B1 — Server-profile state | Statistics survived the router remount and displayed the previous profile's values after a failed request from the next profile. Other server data lived in longer-lived providers and widgets with the same risk. | Publish the active profile, API base and effective credential as one value. A connection change advances the session epoch and replaces the navigator. Server caches follow a data revision, and in-flight completions verify ownership. A refresh or mutation within the session keeps the existing invalidation path. |
| C1 — SQLite compatibility | Published Windows and Linux binaries opened a version 10 fixture, changed the database hash and stamped it version 9. | Check the supported `PRAGMA user_version` range `0…9` before persistent initialization. Live startup and restore validation share that policy. Reject unsupported restore staging before replacing live components and retain it for recovery. |
| D1 — Release gates | The release graph allowed publishing after versioning and building, with no deterministic-verification dependency. | Run the existing deterministic audit inventory in the PR and reusable release workflow. The release build and signing/publish jobs both depend on it. Dependency advisories, live-provider checks and native probes have their own results. |
| D4 — Localization freshness | The existing guard could pass after edits to translation values. Regeneration also disagreed with the Dart formatter on four legacy wrapping lines. | `task i18n` regenerates both outputs. Verification generates and formats temporary output and compares it with the tracked files. Value-only edits fail both checks. The Slang build timestamp was removed from its generated header for reproducibility. |
| X1 — OpenAPI freshness | The tracked schema lacked parts of the registered import, file and update contracts. | The existing exporter supplies the checked-in document and the release copy. Freshness tests cover methods, typed responses and authorization conditions. Packaging independently checks the contract and release version before publication. |

Rejected clean databases and databases whose version exists only in committed WAL frames retain
the exact database and WAL bytes. SQLite can update the transient `-shm` coordination file.
A hot rollback journal is a different case. SQLite must undo uncommitted pages to read the
last committed schema. An explicit probe checked both directions. The engine recovered a committed
version 9 with uncommitted version 10 and opened it, and recovered a committed version 10 with
uncommitted version 9 to the exact committed database hash before rejecting it. The library
restore journal and package update journal remain independent.

The release failure control ran a deliberately failing subprocess and evaluated the actual YAML
`needs` graph with the default success condition. The publish sentinel ran on failure with the
old graph. It was skipped with the new graph and reachable when the check succeeded. The
`release-signing` environment and release-only write permission were present in the new graph.
This verifies the dependency wiring locally. Hosted branch protection and a signed GitHub
production release have no execution evidence in this phase.
[Before](H:/Projects/tsu41-evidence/release-gate-before.log),
[after](H:/Projects/tsu41-evidence/release-gate-after.log)

The golden policy is recorded in the [verification guide](TESTS_AND_AUDIT_GUIDE.md). The full
Flutter suite still reports the three Phase 3.3 differences. The release gate accepts only
those same cases with the exact captured before/after image hashes. A new failure, missing
evidence or a different image fails the gate. The tracked golden images were preserved.

| Work package | Isolated worktree | Implementation and evidence |
| --- | --- | --- |
| A — Flutter B1 | `H:/Projects/tsu41-flutter` | `1d1edf78`, `93478434`, `ad0803b8`. Profile, API, navigator, and cache ownership under `tsundoku-flutter/lib`. Deterministic session tests in `test/shared/api/server_connections_test.dart`, `test/views/server_session_views_test.dart` and the API token settings tests. [Focused tests](H:/Projects/tsu41-evidence/flutter-b1-targeted.log) |
| B — SQLite C1 | `H:/Projects/tsu41-sqlite` | `84d0751b`, `dbcf74af`, `9b7d0c1f`. Schema initializer, backup database/restore validation, startup handling, three focused backend test files and `scripts/verify_native_sqlite_schema.py`. [Work package evidence](H:/Projects/tsu41-evidence/sqlite/c1-summary.txt) |
| C — Engineering D1, D4 and X1 | `H:/Projects/tsu41-engineering` | `cc786c49`, `27d40c03`, `71449a9d`, `5f167fa7`, `9749c2e8`, `c41aa574`. Workflows, Taskfile, audit and packaging commands, generation checks, OpenAPI metadata, export and tests. [Work package evidence](H:/Projects/tsu41-evidence/engineering) |

### Native and backend results

| Verification | Result |
| --- | --- |
| Windows backend | **PASS.** Before the phase, Release ran 836 passes and two Linux-only skips. The integrated Release suite ran 853 passes and two Linux-only skips. Debug with coverage also ran 853 passes and two Linux-only skips after the fixture isolation correction. Live-provider tests are outside the deterministic count. [Before](H:/Projects/tsu41-evidence/backend-before-windows.log), [Release](H:/Projects/tsu41-evidence/backend-after-windows.log), [final Debug](H:/Projects/tsu41-gate-final/reports/baseline-365f7362/backend-tests.log) |
| Linux backend Release | **PASS.** All 855 deterministic cases passed in WSL2 after the fixture correction. [Final test log](H:/Projects/tsu41-evidence/managed-linux-final.log) |
| Windows x64 NativeAOT | **PASS.** Published the reviewed server source and exercised clean and WAL future-version rejection, supported versions 0, 7, 8 and 9, migration retry, live and staged restore validation, storage/auth and backup recovery. The unchanged package probe passed all 12 cases on rerun after an invalid HTTP status line during the first run. [Publish](H:/Projects/tsu41-evidence/native-windows-publish.log), [schema](H:/Projects/tsu41-evidence/native-windows-schema-retry.log), [storage](H:/Projects/tsu41-evidence/native-windows-storage.log), [backup](H:/Projects/tsu41-evidence/native-windows-backup.log), [package](H:/Projects/tsu41-evidence/native-windows-package-retry.log) |
| Linux x64 NativeAOT | **PASS.** Published and ran the same server source in WSL2. The schema, storage, backup and all 10 Linux package journal cases passed. [Publish](H:/Projects/tsu41-evidence/native-linux-publish.log), [native checks](H:/Projects/tsu41-evidence/native-linux-checks.log) |
| Native analysis | Both publishes emitted the existing Serilog IL2067 and FluentValidation IL3050 warnings. Neither emitted an application-owned AOT warning. |

During the Windows migration fault test, the executable emitted the expected fatal SQLite error.
Windows held the process open beyond the original wait. The revised fixture checks that the API
produced no response, reaps that process, and requires a separate successful restart and
migration. The original trace is retained. The Linux probe exited after the injected error.
[Initial Windows probe](H:/Projects/tsu41-evidence/native-windows-schema.log),
[Windows hot journal](H:/Projects/tsu41-evidence/native-windows-hot-journal.log),
[Linux hot journal](H:/Projects/tsu41-evidence/native-linux-hot-journal.log)

### Flutter and engineering checks

- The independent statistics regression failed on the original snapshot and passed after
  integration. The final focused profile suite passed 28 tests. The broader agent run passed
  238 tests, including app integration and architecture guards. The last two-file follow-up
  adds failed web-origin reprobe handling and its focused regression. The integrated analyzer
  reported zero issues. [Before](H:/Projects/tsu41-evidence/flutter-before-stats.log),
  [after](H:/Projects/tsu41-evidence/flutter-after-stats.log),
  [focused](H:/Projects/tsu41-evidence/flutter-b1-targeted.log),
  [broader suite](H:/Projects/tsu41-evidence/flutter-b1-regression.log)
- The first integrated full run reproduced a settings-mirror queue deadlock in the import
  preset fixture. The queue's initial future was created in Flutter's fake clock zone and
  a later asynchronous flush waited for a callback from that blocked zone. Platforms with
  no mirror file now skip the queue. Disk-backed writes start it lazily, remain serialized,
  and clear the completed tail. The existing fixture assertions were preserved.
  [Initial run](H:/Projects/tsu41-integration/reports/baseline-fc555556/flutter-machine.jsonl),
  [focused reproduction](H:/Projects/tsu41-evidence/flutter-preset-hang-before.log),
  [focused rerun](H:/Projects/tsu41-evidence/flutter-preset-hang-after.log)
- A repeated Debug gate exposed seven updater fixture failures. The tests narrowed the process
  temp root before `AppPaths` resolved the test library, so Debug redirected the library to
  the checkout's shared `data-dev`. A signed invalid archive left a database and backup there.
  The fixture now resolves and asserts its library inside the original temp root, then assigns
  a narrower transfer temp root. The existing update and backup assertions passed twice in the
  same checkout with the initial artifacts still present. The fixture uses the existing application sandbox.
  [Repeat failure](H:/Projects/tsu41-integration/reports/baseline-d302e4f9/backend-tests.log),
  [first corrected run](H:/Projects/tsu41-evidence/update-fixture-repeat-1.log),
  [second corrected run](H:/Projects/tsu41-evidence/update-fixture-repeat-2.log)
- The Slang and legacy value-only edits each failed freshness in disposable fixtures. A clean
  `task i18n` left tracked generated output unchanged. Python fixtures now run through the
  SDK selected by the audit. Earlier concurrent calls through the Windows SDK launcher timed
  out before reaching two Dart fixtures. The existing timeouts remain in effect.
  [Localization failure controls](H:/Projects/tsu41-evidence/engineering/localization-negative.log),
  [launcher diagnostic](H:/Projects/tsu41-evidence/integrated-python-tooling-retry.log)
- The tracked OpenAPI document contains 125 paths and 131 schemas. A stale copy failed comparison.
  The Linux JIT export matched the tracked Windows export. Packaging and the audit initially
  contended for the exporter's fixed temporary-directory lock. The three engineering entry
  points now give each export a private scratch root and remove it after the process exits.
  Two concurrent Windows exports from the integrated source passed independently.
  [Linux parity](H:/Projects/tsu41-evidence/openapi-linux-parity.log),
  [initial Windows package](H:/Projects/tsu41-evidence/engineering/windows-portable-shared-temp-failure.log),
  [concurrent export](H:/Projects/tsu41-evidence/engineering/openapi-concurrent.log)
- The engineering worktree's Windows portable build completed with package version `0.9.1`.
  The installed OpenAPI document matched the independent export byte for byte. The checker
  rejected an incorrect package version. Smoke verification checked the Flutter executable
  and AOT snapshot, four API routes, and graceful shutdown. The integrated Linux verification
  covered the published server and host-generated OpenAPI contract. Linux desktop packaging
  was outside this run. [Windows portable build](H:/Projects/tsu41-evidence/engineering/windows-portable-build.log),
  [packaged parity and negative control](H:/Projects/tsu41-evidence/integrated-package-schema.log),
  [artifact smoke](H:/Projects/tsu41-evidence/engineering/windows-portable-smoke.log)

### Integrated gate

`task gate` exited 0 on the clean checkout of `b0ee14447a0abb5ecb8e476f7d883440c3e3a780`
in `H:/Projects/tsu41-gate-final`. The deterministic inventory passed, including Dart and
.NET formatting, both localization freshness checks, script analysis and all 23 Python
tooling tests. Live/advisory checks and full-audit packaging/performance are labelled
`NOT RUN` in this gate. The dedicated NativeAOT and Windows package results are above.
[Execution log](H:/Projects/tsu41-evidence/phase41-verified-gate.log),
[machine results](H:/Projects/tsu41-gate-final/reports/baseline-365f7362/results.json)

The full Flutter run in the final gate recorded 1,450 passes and one skip. The raw exit was 1 for the
three recorded golden assertions. Each current image pair matched the exact prior hashes.
The final policy replay on the machine evidence returned 0 for the release gate and
1 for the strict audit. All 12 Flutter architecture guards passed. [Flutter run](H:/Projects/tsu41-gate-final/reports/baseline-365f7362/flutter-tests.log),
[policy replay](H:/Projects/tsu41-evidence/flutter-verified-policy-replay.log)

Windows backend coverage in the fresh verification worktree measured 60.0% of instrumented
lines and 55.5% of instrumented branches. The Flutter coverage rerun measured 80.36% of
instrumented lines. The Flutter collector did not report branch or function coverage.
[Backend coverage](H:/Projects/tsu41-gate-final/reports/baseline-365f7362/backend-coverage.log),
[Flutter coverage](H:/Projects/tsu41-gate-final/reports/baseline-365f7362/frontend-coverage.log)

### Integration and retained evidence

The reviewed delta is applied to the original `dev` working tree. Verification compares
the original paths with the pre-phase snapshot and all changed paths with the reviewed
integration tree. The verification worktrees, reports and published artifacts are available
for review. The disposable Linux environment was stopped after testing.
[Changed files](H:/Projects/tsu41-evidence/phase41-files.txt),
[pre-application comparison](H:/Projects/tsu41-evidence/final-worktree-before.log),
[post-application comparison](H:/Projects/tsu41-evidence/final-worktree-after.log)

### Phase 4 roadmap

- B1, C1, D1, D4 and X1 are the completed Phase 4.1 work. Keep their tests as preconditions
  for subsequent changes to provider lifetimes, database startup, and publication.
- Keep the three golden cases open for design review. Remove their release exception only
  after each case has an accepted baseline or a verified visual fix. Verify branch requirements
  and a real hosted release separately when the repository and signing environments are available.
- Scope C2 and C3 next around the existing SQLite migration and restore boundaries. Review
  their shared edits before assigning parallel work. A1–A5, B2–B6 and C4–C6 remain deferred.
  Independent backend and Flutter packages can proceed in separate worktrees once their
  contracts and acceptance tests are agreed.

## Phase 4.2 — Transactional consistency and media progress integrity

The verified working tree at the end of Phase 4.1 matched detached snapshot
`0f678f5226e2607f5ee88c531e55d70b76a297e4` on `dev`, whose branch tip was
`4a458428504ca095bd5e2853e0c075562047e704`. Two agents worked in parallel in
`H:/Projects/tsu42-backend` and `H:/Projects/tsu42-flutter`. The native fixture and
integration checks used separate worktrees and disposable libraries.

### C2 · Server transaction boundaries

Create now commits the parent, Added history and TV children together. Edit commits
the parent, child rows and history together. Status changes persist the parent's
domain transition and all season resets when leaving Completed, along with history.
Both progress endpoints commit their counters, promotions, activity timestamps and
history in one transaction per request. State-dependent reads take place under the
same immediate SQLite transaction. Cover retrieval precedes the write transaction.
Cache invalidation and queueing follow the commit.

| Failure boundary | Reopened database assertion |
| --- | --- |
| Create fails on the second TV season | Parent, first season and Added event roll back. Enrichment starts only after a successful retry. |
| Edit fails on the second TV season or manga volume | Parent metadata, child values, and earlier status, score and progress events roll back. |
| Status fails while writing its history event | Both the parent transition and all season resets roll back. A successful Completed-to-Planned or Completed-to-Dropped request persists its season resets. Repeating it adds no duplicate status history. |
| Season progress fails while inserting promotion history | Episode, season status, parent status, activity and the earlier progress event roll back together. |
| Book, manga or game progress fails while writing progress history | The counter, activity and any earlier promotion or status event roll back together. |

All 12 new focused C2 cases failed on the original code. The previous Windows and Linux
NativeAOT binaries also reproduced partial writes and the reset mismatch after restart.
[JIT control](H:/Projects/tsu42-evidence/backend/baseline-jit.log),
[Windows control](H:/Projects/tsu42-evidence/native-windows-before.log),
[Linux control](H:/Projects/tsu42-evidence/native-linux-before.log)

The API still clamps each season write and promotes a season or a show on an exact
zero-to-one transition. A rewind keeps the season status. An explicit parent status
transition resets progress when it leaves Completed. These rules determine the order
of client writes for Keep Status and Undo.

Agent A's backend revision is `19c24d3a`. Its 78 focused JIT tests passed, including
all 12 new file-backed SQLite cases. An independent Release run passed 21 transaction
and HTTP integration tests. Linux Release passed the full 867-test deterministic suite.
[Agent report](H:/Projects/tsu42-evidence/backend/results.md),
[independent Windows run](H:/Projects/tsu42-evidence/backend-independent.log),
[Linux backend suite](H:/Projects/tsu42-evidence/managed-linux-checks.log)

| Published artifact | Result |
| --- | --- |
| Windows x64 | Transaction faults rolled back their related writes, and season resets survived restart. Storage, security, schema compatibility, interrupted backup and restore, and package recovery probes passed. [Publish](H:/Projects/tsu42-evidence/native-windows-publish.log), [transactions](H:/Projects/tsu42-evidence/native-windows-transactions.log), [probe summary](H:/Projects/tsu42-evidence/native-windows-checks.log) |
| Linux x64 under WSL2 | The same executable-level probes passed, including migration retry and package recovery. [Publish](H:/Projects/tsu42-evidence/native-linux-publish.log), [transactions](H:/Projects/tsu42-evidence/native-linux-transactions.log), [probe summary](H:/Projects/tsu42-evidence/native-linux-checks.log) |

Both publishes used server tree `b4ab5235ea26a7a5614a309ba960a103eddd7d89`.
The only reported NativeAOT warnings were the existing Serilog IL2067 and
FluentValidation IL3050 warnings.

### B2 · Flutter writes and Undo

The detail view and series cards use the existing series progress controller to
serialize writes per title. Cards retain their debounce, and detail edits carry the
exact season and episode values. A pending action can show an optimistic value.
Confirmation, recovery after failure, and the next request use the shared controller.

Keep Status finishes the episode write before requesting the previous title status.
Undo waits for queued writes, restores the episode count and then restores the title
status and any drop details. The toast belongs to the active server session. It can
finish after the originating route closes, and a reopened detail route receives the
confirmed state. The controller checks the session revision before sending remaining
requests or publishing completions. A failure reloads the server state when available.

Undo restores title status and episode values using the current API. The season's
status on rewind, transition timestamps and history follow the existing domain rules.
Each HTTP request is atomic on the server. Keep Status and Undo can span multiple
requests, so the client reconciles the result when a later request fails.

Seven deterministic client regressions failed on the original code. The final targeted
run passed 94 tests, including 12 deterministic series cases. The new cases cover rapid
changes across seasons, reopening a detail route before Undo, session and container
disposal, failures in progress and status writes, and the explicit status promotion
that resets Completed before a coalesced card write. The client recalculates episode
steps after that reset. [Before Flutter](H:/Projects/tsu42-evidence/flutter/baseline-deterministic.log),
[focused Flutter](H:/Projects/tsu42-evidence/flutter/final-targeted-with-completed-rebase.log),
[focused analyzer](H:/Projects/tsu42-evidence/flutter/final-analyze-with-completed-rebase.log)

Agent B's Flutter revisions are `c1e2b384` and `7e6cd8b2`. In a separate loopback
check, the final Flutter controller used real HTTP against the published Windows
NativeAOT server. It paired Keep Status with a first episode, detached and reattached
a detail listener before Undo, and reconciled a rejected progress request. The widget
navigation and disposal cases used a stateful fake server with request barriers. The
published Windows and Linux API probes separately restarted the actual server process
and checked persisted progress, status, and both season resets.
[Live controller check](H:/Projects/tsu42-evidence/native-flutter-bridge.log),
[HTTP and shutdown trace](H:/Projects/tsu42-evidence/native-flutter-bridge-server.log)

### Integrated verification and handoff

The final gate ran from clean snapshot `fd73166eb8da7dd206764ede3fc8d9867e946929`
using .NET SDK 10.0.404 on Windows and Flutter 3.50.1. The Linux backend tests
and NativeAOT publish used .NET SDK 10.0.405 under WSL2. The Windows backend suite
passed 865 tests with two Linux-only skips. Linux passed all 867. Flutter analysis
reported zero issues and all 12 architecture guards passed. The full Flutter suite
reported 1,462 passes, one skip and the three recorded Phase 3.3 golden failures.
The release gate compared both images for each failure against the recorded hashes
and found all three pairs byte-identical. Golden baselines were left intact.

`task gate` exited 0 with 20 passing checks, including formatting, localization,
OpenAPI freshness and 23 Python tooling tests. The deterministic gate left the
live and advisory group and the package, smoke and performance group outside its
scope. The Windows and Linux runtime probes above were run separately.
[Gate manifest](H:/Projects/tsu42-gate-final/reports/baseline-fdaadbcc/results.json),
[gate output](H:/Projects/tsu42-evidence/gate-final.log)

The gate measured 60.1% backend line coverage and 55.7% backend branch coverage.
Flutter line coverage was 80.99%. Flutter branch and function coverage were unavailable.
[Backend coverage](H:/Projects/tsu42-gate-final/reports/baseline-fdaadbcc/backend-coverage.log),
[Flutter coverage](H:/Projects/tsu42-gate-final/reports/baseline-fdaadbcc/frontend-coverage.log),
[raw Flutter result](H:/Projects/tsu42-gate-final/reports/baseline-fdaadbcc/flutter-tests.log)

The first integrated gate rejected whitespace in two C# test object initializers.
The correction changed only that fixture's whitespace. A subsequent run exposed
an intermittent book-progress test failure. A fixed 120 ms sleep could expire
before the request or controller callback. The tests now wait for those signals
and keep the same assertions, including the actual debounce timer. The published
server tree and Flutter application code remained the same. The focused run with
the revised fixture and the TV card and detail-view fixtures passed all 48 tests.
[First gate](H:/Projects/tsu42-evidence/gate-before-format.log),
[formatter findings](H:/Projects/tsu42-gate/reports/baseline-df2688b1/dotnet-format.log),
[timing failure](H:/Projects/tsu42-gate/reports/baseline-1d4eb301/flutter-tests.log),
[focused fixture checks](H:/Projects/tsu42-evidence/flutter/final-targeted-with-barriers.log)

| Work package | Changed areas |
| --- | --- |
| A · C2 | `AppDbContext`, media create, edit, status and progress handlers, the season progress handler, and `MediaWriteTransactionTests.cs`. |
| B · B2 | Series and status controllers, media models, detail and TV card widgets, and three Flutter test and fixture files. |
| Integration | The published-artifact transaction probe, deterministic book-card progress fixture, this report and the verification guide. |

The handoff applies the reviewed delta to the existing `dev` working tree. The
comparison checks the prior Phase 4.1 files and the Phase 4.2 delta. Build output,
disposable fixture data and the two agent worktrees stay outside the development
checkout. The disposable Linux environment was stopped after testing. Production
data was untouched. [Changed files](H:/Projects/tsu42-evidence/phase42-files.txt),
[pre-application comparison](H:/Projects/tsu42-evidence/final-worktree-before.log),
[post-application comparison](H:/Projects/tsu42-evidence/final-worktree-after.log)

### Phase 4 roadmap

C2 and B2 close the transaction and series progress work for this phase. Keep their
rollback, retry and session-change regression cases when scoping C3. C3 and the other
Phase 4 packages retain separate implementation scopes.

## Phase 4.3 | Windows termination and workspace lifecycle

13 December 2026, Windows x64, starting at `0cee4d00` on `dev`. Local evidence lives in `reports/phase-4.3/20261213-0254/` in the primary checkout. See the [triage and recovery guide](TESTS_AND_AUDIT_GUIDE.md#windows-native-crash-triage).

### Incident disposition

**The reported Tsundoku.exe system dialog remains unresolved.** The retained Application log before the experiments covered records 1–4993 from November 26 through December 12 UTC. Application Error, WER, Reliability Monitor data, local WER archives and dump metadata supplied no matching server exception record, module, offset, executable hash or stack. Eleven Tsundoku.exe .NET Runtime 1026 events concerned interrupted SQLite migrations, OpenAPI export, desktop update readiness or backup verification. The 23 event 1109 launch failures referenced package test paths. No production profile or library was opened. Only isolated session logs were reviewed.

The wording cannot distinguish stack corruption, an invalid callback, an ABI problem or a different termination. Neither a [fast fail](https://learn.microsoft.com/en-us/cpp/intrinsics/fastfail?view=msvc-170) (`0xc0000409`, where the subtype matters) nor [STATUS_FAIL_FAST_EXCEPTION](https://learn.microsoft.com/en-us/windows/win32/api/errhandlingapi/nf-errhandlingapi-raisefailfastexception) (`0xc0000602`) was established. No WER or protection settings changed.

- Application Error 1000 (record 4325) and WER 1001 (record 4326) at 17:36:47 and 17:36:54 UTC on December 10 identify a different process, Debug `tsundoku_flutter.exe` 0.9.0.1. Reliability history, WER and an existing AMD64 minidump agree on a read access violation (`0xc0000005`) in `nvwgf2umx.dll` 32.0.16.1088 at `+0x606513`, thread 11764. This locates the fault without establishing driver culpability. The dump stayed local.
- The opt-in PowerShell collector passed synthetic provider, event mapping and redaction tests and a local PE, event and session check. It reports separately supplied binary metadata. No registry writes, memory collection or uploads are involved.

### Confirmed defects and verification

1. **Offline migration.** The Release binary built from the starting commit exited with [stack overflow](https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/debugging-a-stack-overflow) `0xc00000fd` on the first offline summary over 65,537 synthetic anime rows. Repeated synchronous reads could accumulate a 24-entry stack allocation per row. The scanner now reuses a per-scan array, sizing the longer fallback by separator count. Both focused runs and the combined Release binary preserved the migrated rows and long-list tags, returned HTTP 200 and shut down cleanly. The reproduced code differs from the suspected fast-fail codes.
2. **Tray lifetime.** A baseline fixture dispatched 100 queued commands after shutdown. The implementation now tracks the owner thread, gates actions, handles early shutdown, destroys windows on their creating thread, reuses the window class, corrects the PostMessageW BOOL return and releases only owned icons. The published NativeAOT fixture passed five callback bursts, invalid commands, duplicate starts, early shutdown and Win64 layout checks. The published server separately passed five minimized launches with 500 posted mouse-move notifications each, tray exit, handle disappearance and code 0.
3. **Update verification.** The polling helper lost the observed server PID, and the desktop probe could query a failed trial while it rolled back. Both regressions failed before correction and passed afterward. The harness now retains the PID and checks data after the replacement window appears. Signed handoff, failed Flutter startup and three file-lock scenarios passed with distinct PIDs and graceful old process exits. Only the installed 0.8.8 test server used a local release handler. The UI had a unique storage identity. Installed fixture copies of the UI and SQLite library carried test-only markers to distinguish them from the signed candidate.

The interop audit covered Windows imports, callback roots, UTF-16 counts, struct sizes, GDI objects, window disposal, console and memory APIs, mutexes, restart and update paths, unsafe code and stack allocations. The Flutter runner and native image/media dependencies were reviewed at repository boundaries. No evidence implicated a codec, marshalling or callback ABI defect in the dialog. A runner font-change path merits observation during teardown. No speculative runner change was made. Details are in `native/findings.md`.

**Published validation.** Release win-x64 0.9.0.0 SHA-256 `68455B04D6C064E03EDC87785B2BE774969E28C58CF5777080414707774B9265`. Serilog IL2067 and FluentValidation IL3050 warnings remain. Portable smoke, native storage, offline genres, media transactions, SQLite protection, backup and all 12 package recovery cases passed. Twelve uploads across six workers, cancellation of an active import, exit during import and three same-profile restarts passed. The 60-second soak completed 60 cycles and three jobs with SQLite integrity, zero errors and zero timeouts.

**Desktop limitations.** Three private desktop cycles covered nine minimize/restore pairs, six duplicate launches and synthetic power broadcasts. The physical machine was never suspended. A posted window-close request did not shut down the server within 120 seconds or in a second 25-second probe. On explicit API shutdown all three servers exited 0 and Flutter exited `0xffffffff`, consistent with the existing CloseBrowser forced-close fallback. The window-close behavior remains unresolved. Graceful update exits were verified independently. None of these trials reproduced the reported dialog.

### Resource decisions

Of 24 initial registrations, 17 clean detached historical worktrees had tips outside dev ancestry. All 17 tips were protected under `refs/tsundoku/archive/phase-4.3/` and in a verified Git bundle. Eleven idle checkouts were removed with Git after checking registrations, dirty and ignored files, process references, exclusive handles and archived logs or golden failures. Six clean checkouts with profile files, five modified checkouts, the primary checkout and the legacy reference stayed in place. The stopped default WSL2 distribution `TsundokuPhase33B` had a historical disposable marker but a later disk write and no verified release of its current contents. It was retained.

The resource ledger records ownership before allocation. The guard sweeps completed work in a finally block and the recovery sweep defaults to a preview. Eleven lifecycle tests passed. Local manifests include `resources.json`, `legacy-apply.json`, `historical-temps.json` and per-sweep reports. Unknown directories, unique evidence, current recovery snapshots and old temporary fixtures without safe deletion approval were retained. No production data was used.

Automatic approval blocked bulk removal of 203 old temporary database directories correlated with passing test records. They remain intact. The closeout manifest records the final disposition of each Phase 4.3 checkout.

### Integration gate

The first gate overlapped NativeAOT publishing and encountered CS2012 on a shared intermediate DLL. The next run reached a Dart VM out-of-memory error during coverage. This occurred in a test process, separate from the reported server dialog. The two affected suites passed 20 tests with one worker. The runner now accepts an optional worker count. One three-worker run was interrupted before completion.

The full rerun of `task gate` at `a59e4f54` with `TSUNDOKU_FLUTTER_TEST_CONCURRENCY=3` passed all 20 checks, exit 0. The backend passed 865 tests with two skips and 60.2% line coverage. Flutter passed 1,464 with one skip, zero failures and 80.99% line coverage. All 37 engineering script tests passed. No golden exception was needed. See `integration/resumed.log` and `integration/retained/reports/baseline-b8ed8dff/`. This audit entry is the only subsequent source-tree change.

## Phase 4.4 | Settings persistence ownership (C3)

Base `e43a3ddc`. [Ownership matrix](SETTINGS_OWNERSHIP.md) and [verification procedure](TESTS_AND_AUDIT_GUIDE.md#verify-settings-ownership). Local evidence is under `reports/phase-4.4/20261213-0430/`. All runs used private fixtures. No schema migration, API redesign, golden regeneration or production profile was required.

### Reproduction

A Release Linux x64 NativeAOT build of the base accepted PUT reading at 3.25 minutes per book page and 8.5 minutes per manga chapter. The reading endpoint and SQLite reported the new values. The unified snapshot still held 1.5 for books. After graceful shutdown and restart the reading endpoint returned 1.5 and 6 and SQLite contained 1.5 again. See `integration/before-values.log`. A successful HTTP response alone was insufficient evidence of persistence.

### Findings and changes

| Boundary | Previous failure mechanism | Correction |
|---|---|---|
| Server routes | Legacy commands wrote projected keys independently. Startup or an unrelated PATCH replayed stale JSONC. Even a priority GET could write an earlier map. | Merge commands on the latest validated server document under the reload lock. Derive related rows in one transaction. Read source defaults without saving and key caches by generation. |
| Publication and backup | The snapshot could advance before projection succeeded. Backup and storage transfer could copy the database and settings from different generations. Legacy restore could project an old file before using restored rows. | Validate composed bytes, replace from a sibling file, compensate a failed commit and expose committed state. Coordinate snapshots and read restored legacy values before projection. |
| SQLite and credentials | Related preferences and provider aliases were written separately. Editing a revoked token could report success. | Read grouped settings with one SELECT, transact related writes, publish live keys after commit and use UPDATE RETURNING for token edits. Contention on a managed directory returns a controlled startup error. |
| Flutter queues | Late reads and optimistic imports could supersede pending edits. A failed tail could block subsequent writes. Direct file writes could truncate the mirror or leave obsolete profile metadata masking fallback. | Serialize session mutations, reject stale completions, surface failures, isolate retries and publish validated desktop files by rename. |
| Flutter controls | Reading speed and local close action had duplicate writes. The latter could replace launch mode. A provider reorder sent priority lists for unrelated media types. | Use one speed PUT, a narrow close-behavior patch for a local server, and a per-type priority patch. Preserve the active session boundary during export and import. |

### Verification

The first gate exposed a header test with no preference store. The isolated test reproduced it. Initializing a test store and asserting both the rendered language and the saved value fixed the fixture. The 15 focused cases passed before the full rerun. An interrupted attempt stopped during Flutter tests. The recovery sweep retained all three worktrees and the next run started from the clean integration commit.

The full Windows `task gate` at `d891efcc` completed all 20 required checks with exit 0 and three Flutter workers. See `integration/retained/reports/baseline-f31afc7b/`. The final documentation update follows this run.

| Check | Result |
|---|---|
| Deterministic backend | 886 passed, two Linux AppImage tests skipped on Windows, 61.0% line coverage. Includes deferred SQLite commit failure after file replacement, rejected serialization and publication, concurrent mutations, reload, cache recovery, migration and restore. |
| Flutter | 1,485 passed, one documentation screenshot test skipped, 81.04% line coverage. Full analysis, architecture guards and existing golden policy passed. Controlled completions cover session switches, rejected device and server writes, late reads, mirror recovery, imports, repeated initialization and navigation. |
| Engineering | All 37 Python tests passed. Formatting, localization generation and OpenAPI freshness passed. |
| Live client | Two independent Flutter test processes used isolated Windows preference storage and two loopback NativeAOT servers. Device view, different reading speeds and a profile-specific preset survived restart and A/B/A switching. This exercised the controller and storage plugin without launching an installed graphical client. |
| Release NativeAOT | Windows and Linux x64 passed the settings, backup recovery and media transaction probes. They exercised five clients, two data directories, lock contention, invalid import, failed projection, reload, graceful shutdown, restart, same-install credential recovery, legacy ZIP restore, interrupted restore and SQLite integrity. |

Windows binary SHA-256 `dd5dc501dfd59d47a89e18fa5388fcfbe06ed201cdde1d990961baa7a2afea3f`. Linux binary SHA-256 `9143adcab073707e22404d25391feeeb231400da8994fc094698c85e063356dc`. Serilog IL2067 and FluentValidation IL3050 warnings remain. See the six `integration/win-*.log` and `integration/linux-*.log` probe results and the two `integration/live-client/` runs.

C3 is resolved for the supported writers. See the [recovery limits](SETTINGS_OWNERSHIP.md#conflict-and-recovery-rules) for external edits, full replacements, interrupted cross-store publication and device storage. Local `commits.md` lists the reviewed commits and focused results. The cleanup record is in `cleanup.json`.

### Phase 4 roadmap

Keep the Phase 1B restore, Phase 4.1 session isolation, Phase 4.2 media transactions and Phase 4.3 workspace checks in the regression set. The earlier intermittent Windows dialog remains unresolved. A1–A5, B3–B6 and C4–C6 stay separate from this settings work. No additional work package started.

## Phase 4.5 | Background jobs and media import

Base `1f3e2421`. The [lifecycle and pipeline diagrams](JOBS_AND_IMPORT.md) define the owners, bounds, recovery and retention policy. The [verification guide](TESTS_AND_AUDIT_GUIDE.md#verify-jobs-and-import) includes runnable probes. Local evidence lives in `reports/phase-4.5/20261213-1702/`. See `jobs/findings.md`, `imports/findings.md`, `measurements.md`, `commits.md` and `cleanup.json`. All work used isolated test profiles and synthetic inputs.

### Reproductions and disposition

| Boundary | Observation on the base | Change and verification |
|---|---|---|
| Admission and cancellation | Two active workers could retain 2,000 additional closures. Cancelling all 2,000 left them queued. One blocked manual worker on Windows accepted the 31st pending request. | Two independent workers retain at most 30 pending jobs each. In the same burst 60 were accepted and 1,940 rejected with zero left queued after cancellation. Explicit HTTP scheduling returns 429 at capacity. |
| Registry and SSE | A snapshot could precede registration. A slow subscriber could lose terminal events through eviction. Duplicate expiry paths and late reports could disagree with worker teardown. | Register and snapshot together. Coalesce by job ID, resnapshot and disconnect on overflow. Settle after scope cleanup. Bound terminal history and reject stale client polls. |
| Import persistence | The published Windows server left a title and an empty list after a trigger aborted membership insertion. Three baseline tests exposed missing season writes and failures to roll back cancellation and membership errors. | Reconcile outside the lock and check the SQLite data version on entry. Persist parents, children, list changes and associated settings in one transaction. Retry after failure, duplicate handling, cancellation and explicit selection tests passed. |
| Optional work | A refused job could leave persisted syncing flags or report a committed operation as failed. | Import passes affected IDs to the same recovery path as other media jobs. Integrated tests check rejected and cancelled batches against real queue and SQLite state. |
| Input and private copies | Separate parsing paths and unrestricted raw bookmark copies complicated size enforcement, cleanup and privacy. | Shared bounded decoding, provider-specific parsers and limited re-importable copies. Only managed files qualify for expiration. Legacy copies require separate user review. |

### Offline enrichment

The first integrated Windows and Linux probes exposed a separate bypass. Direct and linked-source lookups during batch enrichment could go around the aggregator's offline check. The Windows run completed, but logs showed requests to Open Library and its cover service. The Linux probe timed out after an Open Library request. Only synthetic records were involved. Neither run counts as an offline pass.

Both new and merged book tests reproduced a direct provider call before the correction. The worker now reads the existing offline setting once per title. In offline mode, new items use only local database matches and the existing scoring rules. Merged items keep their confirmed associations. Remote artwork and achievement calls are skipped. A mode change applies at the next title boundary. The published probe waits for the active job's terminal SSE event and rejects provider queries and external HTTP entries in server logs. This checks logged providers, without claiming a packet-level network audit.

### Synthetic observations

Windows .NET 10. Five measured runs per version following warmup, with identical fixtures. Job figures are medians of the per-run means. Admission took 1.500 → 0.797 µs per accepted job, rejection 3.947 µs on the new queue, cancellation 0.103 → 1.422 µs and publication 1.310 → 0.229 µs with a paused subscriber. The cancellation call now removes and publishes pending work. Admission denominators differ because the new queue rejects excess work.

For a seeded 8,223-byte Goodreads CSV with 200 rows, 50 matches and 150 additions, median acquisition took 0.084 → 0.064 ms, parsing 0.510 → 0.290 ms, index and matching 9.243 → 5.520 ms, preview 8.726 → 7.107 ms and commit including reconciliation 15,048 → 285 ms. Preview and matching overlap. Managed allocation across stages was 15,094,960 → 14,521,520 bytes. Process peak working set was 108,371,968 → 108,777,472 bytes. The fixture directory grew by 98,304 bytes in both runs. These are endpoint samples for disk use. The debug test host, compiler load, SQLite journaling and filesystem caching limit extrapolation to production. No live provider or background enrichment was timed.

### Integrated verification

Both Release NativeAOT x64 builds from `8e89ee97` passed the job and import, backup, settings and media transaction probes on Windows and Linux (WSL2). Each returned HTTP 429 at saturation, released a queued slot on cancellation, delivered a late terminal snapshot and completed a running job. The injected membership failure left zero titles, lists and links. Retry, queued cancellation after commit, restart, foreign keys, integrity, crash recovery during restore and graceful shutdown passed. The builds retained Serilog IL2067 and FluentValidation IL3050 warnings. SHA-256 values are in `integration/win-offline.sha256` and `integration/final.sha256`.

The first gate failed only the whitespace check on two SocialLib switch expressions. The only source change since publication was to wrap those expressions. The complete `task gate` rerun on `309d7849` passed all 20 checks, exit 0, report `baseline-36f93d5c`. Both reports are retained locally under `integration/retained/reports/`.

| Check | Result |
|---|---|
| Deterministic backend | 925 passed on Windows with 61.8% line coverage. The two Linux-only AppImage cases passed separately in WSL. Live external tests excluded. |
| Integration regressions | 45 job checks, 194 combined checks, 10 import commit retests and 58 offline and lifecycle checks passed. These filters overlap. |
| Flutter | 96 focused tests passed. Full suite passed 1,488, skipped only documentation screenshot generation and failed none. Line coverage was 81.05%. Analysis and 12 architecture guards passed. Golden images unchanged. |
| Engineering | 37 Python tests, script analysis, .NET and Dart formatting, both localization freshness checks, localization guard and OpenAPI freshness passed. |

### Phase 4 roadmap

The two medium opportunities in the [production readiness review](PRODUCTION_READINESS.md#read-only-complexity-review) now have implementation and regression coverage. Keep the Phase 1B restore, 4.1 session, 4.2 media, 4.3 workspace and 4.4 settings checks in the regression set. The earlier intermittent Windows dialog remains unresolved. Separate update handoff, legacy web payload and broader endpoint work remain outside this phase. No further work package started.

## Phase 4.6 — Persistence and build infrastructure

The original Phase 4 reviews used `4981e14d`. All five findings were P2 and still applied to `dev` at `0e6d2ee7`. Confidence was high for each code path. C5 had no runtime measurement. Phase 4.1 had closed C1, D1 and D4, including the future-schema guard, deterministic gate and generation checks. The media transactions, workspace safety, settings ownership and job and import changes in 4.2–4.5 did not remove the remaining causes. The Phase 1B restore journal remains separate from build publication.

### Original scope and acceptance

| Finding and original description | Original recommendation and evidence | Result at integration |
|---|---|---|
| C4 · The test-only EF shim creates a different persistence model inside the server | Move test seeding out of `AppDbContext`. Check `DapperConfiguration`, field preservation and endpoint fixtures. | Removed the fake query and tracking API, flag changes, empty initializer and four unregistered handlers. Test graphs use parent-first inserts and production reads. Native publishes retain Dapper.AOT and explicit conversions. |
| C5 · Repositories repeatedly check the schema while direct SQL callers bypass connection setup | Separate connection configuration from migration in `AppDbContext` and `SqliteSchemaInitializer`. Verify direct progress, history and statistics paths, multiple files and reopen. | The scoped owner configures each open, checks the schema version before writes and closes on failure. Startup chooses WAL per library. Staged restore and fixtures initialize explicitly. Unicode functions and independent cache and offline profiles remain. |
| C6 · List and count queries already disagree on a supported type filter | Build one predicate for list and count in `LoadMediaItemsAsync` and `GetMediaTotalCountAsync`. Exercise the HTTP handler and paging. | `AppendMediaFilters` shares joins, predicates and bindings. The handler also trims promoted types. Detail, projection, ordering and limits stay separate. |
| D2 · Keep audit evidence with its run | Pass the run directory to coverage, payload and SQLite health producers in `audit_runner.dart`. Prove isolation with two roots and a stale shared file. | Each audit owns its summaries, JIT host, package, measurement inputs and outputs. Health checks take the exact checkpointed fixture or skip on a failed or absent export. Standalone defaults remain available. |
| D3 · Publish Linux artifacts after packaging succeeds | Stage the portable bundle and AppImage together in `build.sh`. Test late failures, preservation of local state and successful installation. | Both targets validate staged outputs. Linux generates the image from the same assets before promotion. On handled failure, moves unwind in reverse order. Interrupted stages block replacement. The portable layout, version sources, installer names, signatures and release filenames are unchanged. |

### Implementation and before-and-after checks

**Agent A** owned server persistence and managed tests. Before C4 an orphan insert succeeded after `SaveChangesAsync`. SQLite now rejects it with foreign key error 787. Before C5 a direct open bypassed future-version rejection and a second file stayed in DELETE mode. Both library files now select WAL independently. Reopened handles get the same configuration. SQLite authorization tracing saw zero repeated PRAGMAs across subsequent operations on one open connection. No timing benefit is assumed. Before C6 both baseline NativeAOT binaries reported zero for five books with the padded mixed-case type ` bOoK `. The integrated servers returned five across full, partial and empty pages. The managed cases also cover anime, promoted types, Unicode, linked sources, duplicate exclusion and empty relevance search. Focused runs passed 179, 68 and 76 tests respectively, with overlap.

**Agent B** owned local build and audit scripts. The original shared outputs could overwrite earlier evidence or consume another run's database. Eleven tooling tests passed, including run isolation and missing fixtures. Real payload and health runs on each platform produced independent fixtures with successful integrity checks and no remaining WAL frames. Previously a failed build could leave a new executable alongside an old UI or AppImage. The baseline failed eight assertions in fault tests. All five publication tests now pass. Additional failure injection used substitute build tools with real previously built output. A failed Windows promotion preserved all 67 file hashes. Failed Linux image generation and final promotion each preserved all 58.

**Integration review** preserved the agent commits and merged engineering before persistence. The release workflow could accept missing uploads and modify an existing release. It now requires both archives, the image, the schema and every configured signature before creating a new release. Existing tags are refused. The recovery probe now copies only the executable and native libraries, including Linux `lib/`. The permanent published storage probe checks totals across pages. Fixture-only trigger and legacy SQL use SQLite commands to avoid introducing a Dapper analyzer warning in the test assembly.

### Integrated verification

The Windows and Ubuntu 24.04 WSL2 x64 builds used `./build.sh` with version 0.9.0. Both baseline and integrated builds produced Flutter Release clients and NativeAOT servers. The release code at `607bb69e` remained unchanged through closeout. Subsequent changes were confined to documentation, the published paging probe and test fixtures.

| Check | Result |
|---|---|
| Deterministic gate | The first run at `607bb69e` failed only .NET formatting on DAP005 in the new fixtures. After the fixture correction, `task gate` at `7438ad43` passed all 20 checks, exit 0. The run covered 49 Python tests, script analysis, architecture guards, formatting, OpenAPI and both localization generators. Flutter passed 1,488 with one skip and no failures. Line coverage was 81.05% for Flutter and 61.7% for the backend. Both `baseline-7bc32e94` and `baseline-e616ae87` are retained. |
| Managed reruns | Release suites with `Category!=LiveExternal` passed 933 on Windows with two Linux-only skips and all 935 on Linux. Both reruns passed without DAP005. |
| Native storage and security | Portable smoke and all nine probe groups passed on both platforms. Host, egress, access revocation, redaction, statistics, imports, Unicode and 65,537 offline rows passed. |
| Schema and recovery | Historical, current, negative, newer and WAL-only newer versions, failed migration retry, pending restore, concurrent backup writes, invalid archives, killed restore phases and restart passed. WSL initially exceeded the five-second crash-exit wait after the injected SQLite failure. A trace showed a pipe write during exit. The unchanged script passed with the calling shell's core dump filter set to zero, at the same timeout. |
| Cross-phase checks | Transaction rollback across media, seasons and history, settings write failure, profile isolation, five concurrent clients, credentials, queue saturation, cancellation, terminal SSE, offline import, rollback, retry and duplicate prevention passed. Package recovery passed 12 Windows and 10 Linux cases. |
| Packaging | Both OpenAPI exports matched the checked-in contract (125 paths and 131 schemas). ZIP contents matched 67 Windows and 57 Linux staged files. Linux executable permissions survived. The separate AppImage passed headless read, write and shutdown with extract-and-run. Linux installation and reinstallation preserved synthetic storage selection and a data marker. |
| Publication | Workflow dependencies, YAML and shell syntax, missing-asset and existing-tag failures, simulated release invocation, absent key behavior and three disposable RSA signatures checked locally. A missing key continues to disable in-app installation. No public release or production key was used. |

### Integration record and remaining work

The persistence chain was `d0c52148` → `440327b7` → `8d10dd81`. The build chain was `01672435` → `aad0fe26`. Release checks and package fixtures landed in `aa190223` and `f4004a9f`. Merges `9366003b` and `607bb69e` preserved both histories. See `0f064cb1` for operating guidance, `2db32462` for the published regression and `7438ad43` for fixture commands. The local run directory `reports/phase-4.6/20261213-1923/` contains the original reviews, acceptance criteria, agent reports, test logs, build hashes, `commits.md`, `changed-files.tsv` and `cleanup.json`. See [SQLite ownership](SQLITE_PERSISTENCE.md) and the [verification guide](TESTS_AND_AUDIT_GUIDE.md).

- Keep explicit dependent deletes for historical libraries without complete cascade constraints. Mid-delete fault coverage remains desirable. Rows and totals use separate statements and can observe an intervening commit. No ORM, repository framework, snapshot transaction or migration was added.
- Use separate checkouts for concurrent compiles. The audit isolates evidence and final artifacts while Flutter and .NET intermediate caches belong to the checkout. Promotion is reversible on handled errors. Power loss, a hard kill or failed rollback can require manual inspection of the retained stage.
- Both platforms retained the existing Serilog IL2104 and FluentValidation IL3053 warnings. Hosted release execution, production signing, live providers, graphical launch and FUSE mounting were outside these local checks. Docker and Compose hardening were checked statically because no Docker runtime was available.
- **Phase 4 roadmap.** C1–C6 and D1–D4 now have implementation and regression coverage. Keep the existing safety probes. D5 dependency trials, D6 analyzer policy, separate updater handoff, the intermittent Windows dialog and legacy web payload remain separate work. Phase 4.6 ends here.

## Phase 4.7 — Flutter architecture, dependencies and analyzers

The consolidated Phase 4 review used snapshot `4981e14d`. We compared it with committed `dev` at `99f7cfd9` before assigning changes. Earlier work protected session isolation, progress ordering and settings ownership. It did not resolve the four Flutter findings below. The package removals were trials until the resolved assets, generated code and published binaries were checked.

### Original findings and disposition

| ID | Original finding | Scope and acceptance |
|---|---|---|
| B3 · P2 · High | Media detail tabs have two owners. | The router remembered franchise tabs but left the original media tab in history. Share replacement of the current entry in `app.dart` with `MediaDetailView` in `media_detail_view.dart`. Check Related, a second item, Back, a tab change and Forward, including mouse and keyboard. |
| B4 · P3 · High | Linked sources are decoded twice and fetched again. | `api.dart` exposed raw maps and `LinkedSourcesSection` re-parsed them. Use the existing `LinkedSource` model for all four operations and `MediaDetail`. Check populated, empty and missing payloads, stale completions and the full refresh after a mutation. |
| B5 · P3 · High | `SectionRow` has test callers only. | Only its own fixture instantiated it. Test the production Home heading, count and card tap through `MediaGrid`, then remove the obsolete wrapper and fixture. |
| B6 · P3 · High | `AppShell` duplicates scroll and overlay ownership for fixtures. | The production router always supplied a complete body and disabled shell overlays. Require the body, leave overlays at the root and move extra scrolling and padding into the screenshot harness. Verify desktop, mobile, overlay order, list creation and unchanged goldens. |
| D5 · P3 · Medium | `FluentValidation.DependencyInjectionExtensions` and `slang_build_runner` are removal **candidates**. | Check the generated validator path and Slang CLI independently. Remove only declarations whose removal preserves required runtime, build and analyzer assets, localization, plugins and application startup. |
| D6 · P3 · High | Root and server `.editorconfig` are byte-identical and both declare `root = true`. | The Docker build relied on the server copy. Copy the repository policy into the SDK stage before publish. Compare effective Roslyn settings for server, generator and tests. |
| A6 · P3 · High for repository callers | Small deletion queue. | `5ce036c7` already removed `JobManager.IsCancellationRequested(Guid)`. Remove the unused two-argument `HttpResultMapper.ToHttpResult<T>`, forwarding title and redundant JSON registrations only after checking consumers. Preserve wire behavior and native serialization. |

### Implementation review

**Flutter.** The baseline restored Overview after the user left Related. It also read linked sources while the card placeholder was still visible. The router now updates only the matching route and media ID, preserving the forward stack and unknown-tab fallback. A completed empty or populated projection requires zero linked-source GETs. An omitted or null list uses the typed fallback. A late read cannot replace newer data or cross a session. A mutation renders its result and then refreshes detail for enriched fields. The active grouped grid and shell have direct regression coverage. No second controller, routing framework, new widget storage or golden changes were needed. The focused runs passed 9, 57, 55 and 3 tests, with overlap. The last three cover the null-aware test-data correction after analysis. See [Flutter ownership](../tsundoku-flutter/README.md).

**Dependencies.** `AddFeatures` uses generated scoped validators. Removing `FluentValidation.DependencyInjectionExtensions` 12.1.1 dropped its own compile and runtime DLL. The eight registrations, provider output, 31 compiler analyzer and generator inputs and retained target assets matched. The list regression checks the blank-name validation error and a successful creation. All 23 focused tests passed before and after the trial. The app keeps FluentValidation core, Dapper.AOT and the generators.

The Slang CLI produces the checked-in Dart files. Removing `slang_build_runner` 4.19.0 also removed its exclusive transitive packages `build` 4.0.11 and `dart_style` 3.1.14. All 150 retained packages kept their versions and dependencies. Windows, Linux and Android registrants, CMake files and translations matched. The targeted checks included 30 i18n tests and two negative freshness cases.

**Policy and server.** Both new policy assertions failed before D6 and passed after. The root policy now reaches Docker after restore and before publish. Roslyn effective settings matched for `Program.cs`, `RegistrationGenerator.cs` and `ApiIntegrationTests.cs`. No diagnostic was relaxed. The A6 test set passed 23 before and after removal. `ProblemDetailsFactory` still owns the missing-resource title. Generated metadata retains one registration each for `MuSearchRequest` and `IReadOnlyList<string>`. The new tests cover problem status, title, detail, code, search request fields and token scope arrays. See [dependency and analyzer checks](TESTS_AND_AUDIT_GUIDE.md#verify-dependencies-and-analyzer-ownership).

### Integrated verification

Both complete `task gate` runs passed all 20 checks on Windows. The first, `baseline-83d1c618`, ran on the merged application. The second, `baseline-fb4efc24`, repeated the gate after the Docker export correction. Python tooling went from 51 to 52 passing tests with the new regression. Both runs passed Flutter analysis, architecture guards, Dart and .NET formatting, script analysis, localization guard, Slang and legacy freshness and OpenAPI freshness.

- Flutter passed 1,491 tests including 26 golden cases and 12 architecture cases. The opt-in documentation screenshot fixture requires a separate server and output path and was skipped. No golden regeneration. Line coverage was 81.48%. An existing hit-test warning appeared in focused media detail tests.
- The deterministic backend suite passed 936 on Windows with two Linux-only AppImage skips. Linux passed all 938 including both AppImage cases. Windows line coverage was 61.7% and branch coverage was 57.0%. The gate excludes live provider tests. The suites exercise profile switching, progress and Undo, cancellation, offline imports, credentials, authentication and URL guards.

**Published artifacts.** Built Release from isolated copies of both `99f7cfd9` and `a635e156` with Flutter 3.50.1, the Windows .NET SDK 10.0.404 and Linux SDK 10.0.405 under WSL2. Both baselines passed smoke and native storage. Both final builds passed the same checks plus schema compatibility, media transactions and Undo, backup recovery, settings projection, jobs and import, offline genres and package update. The first Windows update run timed out at the 30-second recovery wait in `check_killed_after_executable`. A full retry passed with unchanged limits, including both Windows restart cases. The cause of the timeout is unconfirmed. Both final distribution trees matched their saved hashes after the probes.

| Release | File count before and after | Native server bytes before and after | Final server SHA-256 |
|---|---:|---:|---|
| Windows x64 | 67 | 38,557,184 | `1f84fb2aa17507cef4d0256fddefbf17762f6fca9df1c87342aade37366a0a3a` |
| Linux x64 including AppImage | 58 | 42,052,344 | `6109272f7303ebfa6fe2b057a875ac509a3fe581a3645f4150ddb2d77d44ec06` |

Both RID-specific target graphs lost only the DI extension. File paths and plugin graphs matched. OpenAPI, genre dictionary and SQLite library hashes matched. Recompiled binaries and compressed notices differed. Distribution totals grew by 235 bytes on Windows and 232 on Linux. The benefit is one fewer registration dependency and one fewer generation path. Serilog IL2104 and FluentValidation IL3053 also occurred on the baselines. Windows reported MSB8029 for the clean builds under disposable temporary paths.

**Android.** Both x86-64 Release APK builds passed fixture signature verification with the v2 scheme and retained all 395 archive paths. Hash changes were confined to compressed notices, the compiled Dart app and three Dart JNI libraries. The initial baseline failed on conflicting Android profile paths. Both successful runs used the same isolated home. No production key, device or emulator was used. Flutter warned of future Kotlin Gradle plugin compatibility work for desktop_drop, device_info_plus, file_picker, package_info_plus and wakelock_plus.

**Docker.** No Docker runtime was available. Rehearsed the Dockerfile SDK inputs and commands on Linux. Restore, NativeAOT publish and native storage passed. The first export and its repeat picked up the development launch profile and inserted different temporary loopback ports in `servers`. The new regression failed before adding `--no-launch-profile`. Two corrected exports matched byte for byte and passed `check_openapi.dart` with 125 paths and 131 schemas. No endpoint or checked-in schema changed. Building the pinned image and testing its runtime layer remain unverified.

**Dependency health.** The merged NuGet advisory check covered four projects. OSV returned no matches for 145 hosted Dart versions, with five entries outside feed coverage. The repository secret heuristic passed. Drift is informational. NuGet reported 159 possible updates across 190 resolved entries and 103 unique packages, with three entries listing only prereleases. Flutter reported 17 outdated and 19 current direct dependencies, none unresolved or marked discontinued. No version upgrade was required.

### Retained scope and remaining debt

- All tracked Flutter package imports were declared. Keep `flutter_lints` for analyzer configuration, the platform media plugins for registration and native playback, and PhotoSauce libraries for distinct codecs. Static searches alone cannot justify dropping `fl_chart`, `cupertino_icons` or `Microsoft.Extensions.Hosting.WindowsServices`. A removal trial would need asset and platform checks. Keep direct usage of transitive SQLitePCLRaw, OpenAPI and Serilog APIs under review. NuGet marks xUnit 2.9.3 and four related test libraries as legacy. Migrating the test runner requires its own compatibility checks.
- No tracked Dart code fell under the platform exclusions. The six category suppressions, 27 specific diagnostic rules, migrations scope and existing project and local exceptions need independent review before changing severity. NativeAOT and trimming checks remain active. Dependency advisories and drift run separately from the deterministic release gate.
- **Phase 4 assessment.** The planned Flutter, persistence and engineering batches now cover B1–B6, C1–C6 and D1–D6, subject to the verification limits above. Phase 4.5 protected A1 job admission, cancellation and terminal progress and the A3 import transaction. The broader backend review still has open items outside the assigned seven IDs. A2 still passes `IServiceProvider` to `QueuedJob.Work`. A3 still collects SocialLib profiles in `ImportMediaHandler`. A4 needs wire-contract tests before aligning validation adapters that differ in `code` and field handling. A5 needs activation-failure and retry tests for the scope opened after update reservation, independently of signed package rollback. The intermittent Windows dialog and legacy web payload remain open. Phase 4.7 ends here.

### Integration record

Agent B's independent trials were `24b05fa9`, `9ed73b55` and `0ec34586`. The orchestrator checked A6 in `3cb11a2a`, merged the engineering changes in `73ac5453` and recorded the verification procedure in `f22204d3`. Agent A serialized the shared router and view edits in `c6cd5315`, `594c1ccc`, `f73381e1`, `6d6e8652` and the test correction `f0d7ae0c`. Merge `a635e156` combined both reviewed histories for verification. The Flutter guide followed in `13ee4120`. The rehearsal exposed a separate Docker export issue. Commit `a6b59b74` includes the command correction, regression check and run instructions. It leaves the desktop and Android build inputs unchanged.

The local evidence directory `reports/phase-4.7/20261213-2314/` keeps the original consolidated review and appendices, scope in `contract.txt`, agent reports in `flutter/findings.md` and `engineering/findings.md`, and integrated logs and artifact comparisons in `integration/`. See `commits.md` for full hashes, `changed-files.tsv` for the file inventory and `cleanup.json` for workspace disposition.

## Phase 4.8 — Job polling, synchronization claims and update activation

The final architecture review identified three possible failures. Each was reproduced with synthetic fixtures on `dev` at `8b5c1f53` before changing the corresponding production path. No migration, endpoint, dependency, timeout or queue limit changed. The [verification guide](TESTS_AND_AUDIT_GUIDE.md#verify-jobs-and-import) lists the tests and published probes.

### Failure evidence and corrections

| Owner | Controlled failure | Change and regression evidence |
| --- | --- | --- |
| A · Flutter polling (A1) | Starting the next poll invalidated the previous request. With quiet SSE, 36 successful HTTP responses across 71 simulated seconds left the job `Failed`. The two-second poll interval was shorter than the controlled response time. | `1b67fe41` retires older requests only on success. A pending poll records which job IDs have received accepted events or been evicted. Disconnect invalidates the generation and outstanding polls. A cancelled timer cannot stop its replacement. All 68 focused tests passed, including eight new cases for overlap, order, retry, SSE, eviction, session reset and timer lifetime. |
| B · Cancellation cleanup | Job A computed an unclaimed list, paused, then cleared a new owner's `Syncing` write from another connection. Five job-body cancellation paths also wrote stale state. Refresh, create and pending-match work set `Failed`. Enrichment and batch cleanup set `Ready`. | `aee76e80` takes the SQLite writer before sampling ownership. The manager lock only snapshots owners and retires a finishing batch. Cleanup uses the running token to identify its own work, then conditionally updates only status and timestamp. All six reproductions passed in the 68-test run. |
| B · Optional admission | With that first fix in place, cancelling an older owner on the clock read between a committed match choice and enqueue still cleared the new `Syncing` flag. | `016001dc` registers the IDs before the pending-match write or before import commits. The same list identifies the request through transfer to the queue under the manager lock. Rejection or interruption withdraws it. The expanded run passed 71 tests including the handoff, queue saturation and interruption. |
| C · Updater (A5) | Scope creation, a missing service, invalid type and dependency activation all failed outside the old worker catch. Progress stayed at `downloading` in four cases. The first transfer failure was a passing control. | `b72efc9f` publishes a tracked task with the reservation. It awaits scheduling, typed resolution, execution and scope disposal. All eight lifecycle cases passed, including scheduler failure and a mismatched tracker. Windows passed 60 focused tests with two Linux-only skips. |

**Lifecycle boundaries.** The client keeps its existing polling cadence. Newer successes supersede older responses, failed requests remain retryable and an unchanged active snapshot renews the safety timer. The first expanded Flutter run exposed three test setup errors. Advancing the fake clock through Dio's zero-delay events made the barriers deterministic. No production timer was extended.

SQLite serializes a later writer behind cleanup. A newer claim already written is protected by the queued, running or preparing owner. No database operation runs under the global manager lock. A retiring batch stops blocking other finalizers. Pending candidates still determine the fallback to `NeedsReview`. The existing startup repair remains available if cleanup itself cannot write. This change addresses cancellation and recovery within one server. It leaves concurrent successful metadata edits under their existing merge rules.

Update validation and request cancellation precede reservation. Duplicates share the active operation. An accepted worker outlives its initiating HTTP request and must resolve a scoped service using the same progress tracker. Pre-handoff failures settle as `failed` and permit a fresh attempt. Successful activation retains the existing `restarting` handoff to the verified package worker. Package startup, acceptance and rollback remain responsible for completion. There is no new wire stage or background execution framework.

### Integrated verification

- **Build and tests.** `task gate` passed all 20 enabled checks on `aed450ab` in a clean worktree. Windows passed 954 deterministic backend tests with both Linux-only AppImage cases skipped. Flutter analysis passed. The raw suite passed 1,499 tests with zero failures and one opt-in documentation screenshot skipped. All 26 golden tests passed without an exception or regeneration. The 12 architecture guards, Dart and .NET formatting, OpenAPI and localization checks, script analysis and 52 Python checks passed. The gate excludes live and advisory checks, packaging and performance measurements. Linux Release passed 956 deterministic backend tests with no skips, including both AppImage tests. Live external providers were excluded.
- **Published servers.** Windows x64 and Linux x64 Release NativeAOT each passed eight probe groups covering jobs and offline import, package update, backup and restore, media transactions, settings, schema, offline genres and native storage. Each run checked three same-title queued cancellations against one live owner, exact job IDs on SSE, the last release, restart, SQLite integrity and foreign keys, and graceful shutdown. Windows passed 12 package scenarios and Linux passed 10. The probes left each published directory byte-identical.
- **Fault injection.** On each OS the fixture passed eight overlapping claim races, cancellation during optional admission, final release, integrity and foreign-key checks. It exercised pre-cancellation, scheduler rejection, scope failure, missing or invalid service, activation failure, duplicate suppression, cancellation after acceptance, first transfer failure and retry. The separate NativeAOT fixture references the same server sources. It uses two SQLite connections, an ephemeral key and a fake release transport. Retries deliberately stop at the first transfer. Separate probes exercise package installation and rollback on unmodified server binaries. No live release was installed.
- **Reproduction notes.** The first Linux server and fixture publish commands received a split MSBuild argument from PowerShell. Quoting the switch at the WSL boundary fixed the invocation. The fixture was requeued after two BuildMgr queue timeouts. Its Linux project reference required an explicit `linux-x64` default for the server to match self-contained publication. The temporary `Directory.Build.props` used for this fixture is retained with the evidence. Neither shipping project was reconfigured. Both server publishes still report Serilog IL2104 and FluentValidation IL3053. The standalone fixtures also report MVC trimming and AOT warnings (IL2026 and IL3053). No diagnostics were suppressed.

### Integration and maintenance

The independent updates and polling commits were integrated in `2ae8dbec` and `867f1b41`. Merge `a26a32e2` brought in the two ordered claim fixes and supplied the production sources for both native builds. Commit `aed450ab` added the same-title probe used on each platform and its instructions. The final audit commit changes documentation only.

Evidence under `reports/phase-4.8/20261214-0302/` includes the three agent reports in `polling/`, `claims/` and `activation/` as `findings.md`, the reproduction patches and before/after logs, and the gate report, native fixture sources, outputs and artifact hashes under `integration/`. See `commits.md`, `changed-files.tsv` and `cleanup.json` for the final commit chain, inventory and resource disposition.

Close the three reproduced reliability risks. Keep A2 job service resolution, A3 SocialLib orchestration and A4 validation wire contracts on the independent maintenance list. Retain the Windows crash investigation, legacy web payload review, Docker runtime verification, test runner migration, Android Kotlin compatibility, trimming diagnostics and golden baseline policy as separate work. This batch ends at Phase 4.8.
