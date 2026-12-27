# Engineering checks and measurement

The checked-in [engineering baseline and closure](AUDIT_REPORT.md) records an actual audit. Generated per-run evidence is written to `reports/`, outside version control.

## Maintenance verification

Follow [centralized verification](../AGENTS.md#verify-and-integrate). Only the lead submits builds, restores, compiling tests, heavy checks and the integrated gate. Run lightweight checks and ordinary probes on prebuilt artifacts directly. Keep each run registered and retain logs externally. The local maintenance scripts and command inventory are in `H:/Projects/tsu-m634-01/i`. Register fresh roots and update every path guard before replay.

- Run `MediaAssetDeletionTests`, `MediaDeletionIntegrityTests`, `MediaMetadataApplierTests` and backup tests. Abort UPDATE on a disposable title. Verify the persisted references and both renditions, then retry. Exercise a second WAL writer, shared URLs, linked parents, malformed gallery JSON and a held backup lease. On Windows the link fixture requires symbolic link creation rights.
- Include `BatchImportScopeTests`, `MangalibImportHandlerTests`, job lifecycle and stream tests. Verify scope disposal on failed activation, cancellation and authorization with fake HTTP. On both published servers use `probe.py` to check validation, legacy errors, uploads, rollback, import visibility, deletion, restart and integrity.
- From the Flutter project run the API, Windows close and progressive library tests. After `flutter build windows --release --no-pub`, explicitly build `cmake --build build/windows/x64 --config Release --target runner_lifecycle_test`. Run `build/windows/x64/runner/tests/Release/runner_lifecycle_test.exe` with `windows/flutter/ephemeral` on the process DLL path. It checks font notifications before and during teardown and stays outside the release bundle.
- Use an isolated Windows desktop and the deterministic 10k seed. Check direct hide and minimize separately, complete and cancel offline work with SSE consumers, restore and stop via the API. Check both exit codes. A desktop without a working notification area cannot verify the tray exit action.
- Run `python -B -m unittest -v scripts.test_release_publication` with Git Bash and OpenSSL on Windows. The test generates temporary keys and substitutes the publisher locally. Run the separate `scripts/security_audit.dart` for current advisory data. Neither live providers nor production credentials are required.

## Phase 6.1 data integrity

Use the registered integration checkout and fresh disposable libraries. Run the following focused tests through BuildMgr on Windows. The ordinary gate already includes them.

```powershell
buildmgr.exe run --agent codex dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj -c Release --filter "FullyQualifiedName~MediaDeletionIntegrityTests|FullyQualifiedName~ImportCacheVisibilityTests|FullyQualifiedName~StatsPublicationTests|FullyQualifiedName~FlatPageSnapshotTests"
```

Abort the parent DELETE with a fixture-only trigger. Check the original rows, files, cache and franchise preference from another connection. Repeat without the trigger, release the stale worker, reopen and run integrity and foreign-key checks. Assert pending proposal IDs separately because foreign_key_check cannot see JSON references.

Warm grouped pages, member counts, search, advanced statistics and taste data before a non-Steam import. Keep enrichment queued, reject it or cancel it. Verify the commit immediately, including a status-only merge. Also fail a list insertion and verify rollback. Interrupt a statistics calculation at cache publication. In a separate WAL fixture, commit a deletion from a search function while the list SELECT is active. The response must have the original row and total, then the next request must have neither.

For published probes see the external Phase 6.1 evidence at `H:/Projects/tsu61-2e40-01/i`. Register fresh paths before adapting the guarded staging and probe scripts. Run only on isolated offline profiles. Two deliberately triggered HTTP failures exercise rollback for single and bulk deletion. A count mismatch must reject the reset. Check persisted rows, list memberships and history before the successful retries, after restart and after shutdown.

## Phase 5.5 replay

[Stability and resource ownership](STABILITY.md) records the integrated run. The scripts, manifests, paired counts and samples live at `H:/Projects/tsu55-b446-01`. Use a new registered root and adapt its path guards and manifests first. Keep the originals read-only.

1. See `a/REPORT.md` and `b/REPORT.md` for focused red/green tests, adapter and fake-clock controls. Publish the servers and clients from the recorded SHAs using the first lines of `i/winpub.log`, `win-release.log`, `linux.log` and `linux-flutter.log`. Use BuildMgr Balanced for compilation and heavy tests. Preserve the Linux worker limits. Verify the Release hashes before introducing the Profile-only entry point into a separate export.
2. Use `i/setupseed.py` with a disposable blank database, then `python -B seed.py 10000` from the external script directory. Record the new database hash and use copies of that same seed for both platforms. `stage_linux.py` verifies the archive and database. Do not copy real profiles or credentials. All servers use isolated paths, loopback and offline imports.
3. On Windows run `python -B desktop.py run.py MODE` using absolute script paths. The wrapper creates a separate desktop. Use `control1` through `control3` and `after1` through `after3` for the six Release probes. `diag` and `diag2` require the diagnostic build. Use `win` once for 30 cycles at 118 seconds. Under WSL2 as the disposable non-root owner, `python3 -B linux.py fixture` runs 20 cycles at 90 seconds. Serialize the two heavy workloads with builds. Preserve incomplete runs and isolate replacement fixtures.
4. Read `win.csv` and `linux-fixture.csv` with their JSONL events. Run `python -B summary.py linux-fixture win`, `python -B counts.py diff linux-fixture win` and `python -B matched.py` on copies. The raw pair CPU resets on client changes. Use the summary's PID-adjusted CPU. Match cycles before closing the client and separate guest monotonic from wall time.
5. Run the existing `task gate` once on integration. Preserve all logs and raw golden comparisons. Keep `CLEANUP.md` and evidence outside disposable roots and retire only verified resources through the workspace lifecycle.

## Phase 5.4 replay

See [Idle runtime resources](IDLE_RUNTIME.md). Evidence for this run lives at `H:/Projects/tsu54-ba0c-01`. Use a fresh registered root, disposable profiles and loopback ports. Adapt the allowlists in the scripts first. Keep previous evidence read-only. Replaying a script in its original location can overwrite results. Route compilation and heavy checks through BuildMgr Balanced, serialize batches and record admission separately. Use the existing gate for full coverage.

1. For the backend control apply only `a/regression.patch` to the original tree and run the focused filter from `a/baseline.log`. Compare with the fixed tree. The staggered expiry test advances a controlled clock by one microsecond per timestamp read. The SQLite test checks state on entry to the next middleware with pooling disabled. For Flutter use `b/prepare.py` and the fake-clock controls in `b/baseline_test.dart` alongside the fixed controller tests. Neither test estimates process CPU.
2. Publish the original and integrated Windows servers to separate outputs. Verify the 5.3 Windows Release client hash or rebuild it from the recorded revision. Use `i/stage.py` to export the verified candidate. Resolve the committed Flutter lockfile offline. Save the normal Release bundle separately before adding `i/observe54.dart` as a diagnostic entry point in a disposable export. Use Profile only for attribution. Linux uses `i/stage_linux.py`, offline Flutter dependency setup and `i/linux.sh` under WSL2.
3. Create a blank database by starting and shutting down the base server once with `i/setupseed.py`. Run `i/seed.py 1000 10000`. Confirm the row counts and checksums from `i/datasets.jsonl`. Each trial copies one pristine seed. Never pass an existing configuration or data directory. The observer verifies redirected Windows known folders, owned windows, image paths and the noninteractive desktop.
4. Use `i/desktop.py` to launch `i/run.py` with the recorded batch identifiers. The pilot is a functional warm-up. Measure the authenticated stream fan-out separately from the desktop walkthrough and fresh Home launches. Keep the abbreviated pilot out of statistics. Window samples start after stabilization and exclude telemetry and job snapshot requests. Read server request counts with the logging exclusions in mind. The VM service endpoint and synthetic bearer token are private to each trial.
5. To isolate the refresh check, run `i/due.py` with the published SQLite library and original query from `i/plan.json`. Check the normalized SQL against the integrated worker. Use `i/restage.py` to validate the incremental Windows and WSL trees. Publish the final servers and run `i/linux_final.sh` for the WSL probe. Compare the intermediate and final headless servers with `i/sweep54.py` and `i/sweep_metrics.py`. Use five seconds of stabilization before each 60 s passive sample. The first cycle is due 45 seconds after startup.
6. Regenerate the CSV files using `i/metrics.py`. Match observations by arm, scenario, size and trial. Inspect the raw JSONL for missing terminal events, interference, errors or forced shutdown before accepting any comparison. Compare medians and ranges only for repeated observations. Verify retained evidence and run the lifecycle sweep after integration.

## Phase 5.3 replay

See [Flutter rendering and artwork](FLUTTER_RENDERING.md). The external evidence directory is `H:/Projects/tsu53-d1ac-01`. Use a new registered run with its own exports and profiles. Adjust the probe allowlists to match those roots. Never point the observer at an existing profile. Observe the shared BuildMgr Balanced queue for local builds, tests and workloads, including WSL. Exclude queue waits in each agent's `schedule.jsonl`.

1. Use the header and grid widget tests with the original implementation to verify that the controlled transitions actually expose repeat work. Repeat on the integrated revision. The image test binds a temporary loopback server and checks detached decoded images and live widgets. The external traffic probe expands this to 16 thumbnails.
2. Export `tsundoku-flutter` from each revision. Resolve the committed lockfile offline. Build Windows Release first. In a disposable export apply `i/prepare.py` with the supplied template for Profile only. Its alternate entry point is `lib/frame_probe.dart`. Save both bundles and verify the source hashes before the next build. Never ship this instrumentation.
3. Generate matching 1k and 10k synthetic responses and WebP files with `i/fixture.py`. Use `i/desktop.py` with `i/run.py` to isolate the Windows desktop, redirect known folders and serve only loopback fixtures. Confirm the two scroll offsets, item-specific refresh, search results and job completion. Keep the Profile and Release series separate. Compare three launches per arm after warm-up, alternating order. Use `i/metrics.py` to summarize JSONL records. Retain invalid runs with reasons. Report ranges and medians.
4. For integration run `task gate` once on the combined tree with no live service on the optional test port 5000. Check the raw suite and the allowed golden pairs separately. Build Linux Release and exercise the focused widget cases on Linux. VM and engine traces cannot certify physical presentation.

## Phase 5.2 replay

Start with the [revision and fixture matrix](PAGINATION_MEMORY_STARTUP.md). The reference evidence is external at `H:/Projects/tsu52-f581-01`. Use a fresh registered root, allowlist and output tags. Keep the original evidence read-only. Register each fixture and profile before creation. Use the [current centralized execution policy](../AGENTS.md#verify-and-integrate) for builds, tests and measurements. Keep setup separate. Serialize the WSL jobs in the same queue.

1. Export the recorded revisions with `archive52.py`. Publish Release win-x64 and linux-x64 servers to distinct locations. Build Windows Flutter Release with the enforced lockfile. Use `bootstrap.py` and `seed.py` against the isolated blank 5.1 server. Verify copied hashes, counts and foreign keys before measuring. Use `stage.py` for the Linux copies.
2. Run `equivalence.py` for base then final and `race.py` on those separate 1k copies after capturing the oracle. Compare the full payloads, ordering and total headers. Check that concurrent reads match a complete version and reads after a write return fresh data.
3. Replay `batch52.py` jobs `win`, `linux` and `scale` separately. Use one fresh process per arm per trial. Preserve trial zero as warm-up. Measure the first page, exact repeat, next page, deep jump, deep repeat, nearby and random offsets, filter changes, all 500-card search-field pages and invalidation. In a separate process compare a warm page before and after the three-second timer. Record host load, failed trials, queue waits and application durations separately.
4. Use `client.py` for the Windows Release launch series. Keep the private desktop, redirected known folders, loopback-only observer, profile lifetime and idle interval identical. Record first cover demand separately from frame timing. Use the Profile replay in `b/REPORT.md` for object ownership and navigation. The SQL and startup experiments in `a/REPORT.md` and `c/REPORT.md` run on disposable exports.
5. Check every fixture with `validate.py`. Recompute `aggregate.py` and `uimetrics.py` with the exclusion records. Review both distributions and individual pairs. Use the strict golden command separately from the policy gate. Retain all comparisons before cleanup. Apply the registered workspace release procedure only after integration and owner shutdown.

## Large-library regression checks

Follow the [Phase 5.1 protocol](LARGE_LIBRARY_PERFORMANCE.md#reproducing-the-comparison) on registered synthetic data roots. Retain the raw run directory separately from disposable worktrees. Run the deterministic gate and dependency audit before interpreting timings. On the local Windows builder use the shared queue for each command. Set `$evidenceDir` to a new registered evidence directory.

```powershell
C:/Users/Admin/AppData/Local/BuildMgr/buildmgr.exe run --agent codex task gate
C:/Users/Admin/AppData/Local/BuildMgr/buildmgr.exe run --agent codex dart run scripts/security_audit.dart --reports-dir="$evidenceDir"
```

Compare complete payloads and total headers for every sort, filter and page slice. Exercise both franchise counting modes. Include a deep grouped page after a warm first page, the first 500-card page and a complete client sweep. Track elapsed time to terminal job success independently of progress markers. Use controlled barriers for later-page failures and profile switches. Keep published timings separate from instrumented handler, widget and SQL replay tests.

## Windows native crash triage

Record local time with offset, build and whether startup, tray use, an import, update or exit was in progress. Keep the server (`Tsundoku.exe`) and Flutter (`tsundoku_flutter.exe`) separate. Run this read-only collector locally soon after a failure. Omit either optional file argument unless the matching executable or an explicitly selected session is available.

```powershell
powershell -NoProfile -File scripts/collect_windows_crash.ps1 -Days 7
powershell -NoProfile -File scripts/collect_windows_crash.ps1 -Days 7 -Executable $binary -SessionLog $session
powershell -NoProfile -File scripts/test_windows_crash.ps1
```

The collector selects Application Error 1000, WER 1001 and .NET Runtime 1026 metadata. It omits free text, paths and dump contents. The optional PE version, architecture and SHA-256 describe the supplied file. Verify it was the failing build. Session markers cover the last 5,000 lines in local time. Correlate with UTC events, Reliability Monitor and any existing local WER or CrashDumps metadata. An empty result leaves the failure unresolved.

Keep matching symbols and dumps private. With an existing matching dump, use WinDbg locally (`!analyze -v`, `.ecxr`, `k`, `lmvm <module>`). Record the exception, first parameter for [fast fail](https://learn.microsoft.com/en-us/cpp/intrinsics/fastfail?view=msvc-170), thread, module version and offset, and sanitized frames. Do not copy raw output, secrets, process arguments, library contents or dumps into source control or external services. If evidence is insufficient, obtain explicit user approval **before** changing WER. Limit [LocalDumps](https://learn.microsoft.com/en-us/windows/win32/wer/collecting-user-mode-dumps) to the exact executable, a restricted local folder, a low count and DumpType 1. Save previous per-app values first, restore them after the attempt and leave global collection and Windows protections unchanged.

### Reproduce on a disposable Windows x64 checkout

Use a private test desktop, loopback and fresh temporary storage. Keep both TEMP and TMP outside user profiles containing application data. Run from an isolated checkout with an interactive shell for the tray fixture. Finish publishing before running `task gate` because both can write the same intermediate DLL. Set `$out` to an absolute, new evidence directory **outside** this checkout. Use the current VERSION and a fresh output directory for each run.

```powershell
$v = (Get-Content VERSION -Raw).Trim()
dotnet publish MediaTracker.Server -c Release -r win-x64 "-p:Version=$v" -p:TrimmerSingleWarn=false -o reports/native
$binary = (Resolve-Path reports/native/Tsundoku.exe).Path
dotnet publish scripts/fixtures/WindowsTray -c Release -o reports/tray
& reports/tray/TrayFixture.exe
python scripts/verify_native_offline_genres.py $binary "$out/genres.log"
python scripts/verify_native_storage.py $binary "$out/storage.log"
python scripts/verify_native_media_transactions.py $binary "$out/transactions"
python scripts/verify_native_sqlite_schema.py $binary "$out/schema"
python scripts/verify_native_backup.py $binary "$out/backup"
python scripts/verify_package_update.py $binary "$out/package" --release-tag "v$v"
```

Check each exit code. The offline fixture exercises 65,537 synthetic rows and the long genre list fallback. The tray fixture posts messages only to its own window. For artifact smoke, add the matching release UI and OpenAPI export to a **copy** of the package, then run `dart run scripts/smoke_test_artifact.dart <copied-exe>`. Use the signed desktop fixture below for graceful handoff and failed startup. Verify distinct server and window PIDs and restored data. For an intermittent failure, repeat duplicate launches, minimize/restore, tray actions, simultaneous cover uploads, import cancellation and shutdown during import. Test physical suspend only on a dedicated host. Stop if a new crash occurs and collect metadata before retrying.

## Workspace lifecycle

Run `scripts/workspace_lifecycle.py` from the primary `dev` checkout. Each run owns one ignored `reports/<phase>/<run-id>/` directory. Register the orchestrator's integration worktree and each agent separately, with unique agent IDs and `task/...` branches. The following PowerShell example uses a sibling path and an initially unused branch.

```powershell
$run = 'reports/phase-example/run-001'
$tool = 'scripts/workspace_lifecycle.py'
$path = Join-Path (Split-Path (Get-Location).Path -Parent) 'tsu-example-agent-a'
python $tool --run $run create --task example --agent a --owner agent-a --path $path --branch task/example-a --base dev
```

The tool saves a planned record before checkout and binds it to Git registration, a unique marker and filesystem identity. Use `bind --agent a --head <full-sha>` only to recover a previously recorded, verified, unbound checkout. Never adopt a directory based on its name. Record any other temporary roots, installations, private profiles and distributions before creation with the same ownership fields in a separate manifest under the run. Isolate all build outputs. Record child PIDs with launch time and image, stop only matching fixtures and wait for handles to close in `finally`, including on cancellation or failure.

Review agent diffs, focused tests and exact SHAs in the integration checkout. Merge with ancestry preserved. Verify the combination, then fast-forward `dev` after checking user changes. Confirm owners stopped and check processes, open handles, Git status including ignored files and evidence retention. Archive unique outputs before removing proven disposable builds. Only then attest the facts below for each resource.

```powershell
$head = git -C $path rev-parse HEAD
python $tool --run $run complete --agent a --head $head --owner-stopped --tests-passed --integration-passed --evidence-retained --idle
python $tool --run $run sweep
python $tool --run $run sweep --apply
git worktree list --porcelain
```

Wrap orchestration with `python scripts/workspace_lifecycle.py --run <run> guard --apply -- <program> <args>` for a final sweep on normal exit, failure or recoverable interruption. After a forced stop, reconcile the manifest, check owners again and start with a dry sweep. Inspect every `cleanup-*.json` outcome. Only complete, owned, integrated and clean worktrees qualify. Ignored files, active processes, inaccessible handles, changes or conflicting records can block removal. The tool does not delete arbitrary directories, kill processes or unregister WSL. Keep ambiguous resources pending explicit user approval. Verify exact task ownership, stopped state and retained evidence before retiring any disposable distribution.

Retain audit reports, test and build logs, fault injection results, sanitized crash metadata, measurements, commit lists and cleanup decisions under the run directory. Verify copies by hash before releasing temporary storage. Keep unique evidence and recovery snapshots until reviewed and explicitly released. Never expire them solely by age or phase completion.

## Run the baseline

On a memory-constrained runner, set `TSUNDOKU_FLUTTER_TEST_CONCURRENCY` to a positive integer in the gate process environment (for example, `3`). This limits simultaneous Flutter test workers and preserves the full suite, coverage and golden comparisons. Leave it unset for Flutter's default. Treat a VM service disappearance or an incomplete machine report as a failed run and retain its evidence.

1. Create a clean registered task worktree with a short path. On Windows, use a short path outside `%TEMP%` for the desktop package build. Keep the existing app profile, installed artifact and offline databases outside that checkout.
2. Install the SDKs recorded in the baseline and Python 3 for the engineering script tests. Restore the locked Flutter dependencies (`flutter pub get` in `tsundoku-flutter`) and .NET dependencies. `dotnet tool restore` restores the pinned EventPipe utilities from `dotnet-tools.json` when the profiling checks are selected.
3. Run `task gate` for the deterministic checks or `task audit` for the broader baseline. The shared inventory runs the Release JIT build and OpenAPI export, deterministic backend tests with Debug PDBs, the full Flutter suite, coverage, architecture guards, format and analyzer checks, localization checks and engineering script tests. The broader baseline adds separately reported live provider tests, dependency advisories and source heuristics. Use `task audit -- --full` to add the NativeAOT portable release build, artifact smoke, published NativeAOT storage verification, benchmarks, a 500-row stress run and synthetic server measurements. A package failure triggers a standalone publish to help diagnose server toolchain failures. In PowerShell, set `TSUNDOKU_BASH` to the actual Git Bash executable if `bash` resolves to the WSL launcher. Use a separate disposable checkout per concurrent build. The .NET and Flutter intermediate directories are still shared within a checkout.
4. Open `reports/baseline-*/AUDIT_REPORT.md` for the current invocation. `results.json` and the adjacent logs preserve command outcomes and exit codes. A failed gate returns a nonzero exit code after independent checks finish. Missing prerequisites are recorded as `NOT RUN` where applicable. Each run keeps its coverage summaries, schema host, profile traces and component JSON under the same baseline directory. Full audits also stage a private `dist/` there. A successful payload probe must supply that run's checkpointed `tracker.db` for SQLite health. Missing or failed payload generation records `NOT RUN`, even when another fixture exists. Standalone commands keep their `reports/` defaults. Use `--reports-dir=<fresh-root>` for isolated output and `--server=<absolute-binary>` for an explicit measurement target.

You can run `dart run scripts/audit_runner.dart gate` or `dart run scripts/audit_runner.dart audit [--full]` directly. `task check` checks formatting and static analysis, `task test` runs tests, and `task coverage` collects coverage. `task fix` formats and invokes `task i18n`. `task visual:approve` updates reference images for an independently reviewed change. The pre-commit hook in `.githooks` checks staged Flutter localization changes. It requires `git config core.hooksPath .githooks` per checkout configuration. Its full-source equivalent is `dart tool/check_ui_localization.dart --all` from `tsundoku-flutter`.

## Pull request and release checks

The [engineering workflow](../.github/workflows/engineering.yml) runs `task gate`'s underlying command on Windows with Flutter 3.50.1 and uploads `reports/baseline-*/` even when the gate fails. The [release workflow](../.github/workflows/release.yml) calls that workflow on the release commit. Both native package builds depend on it. Publishing also requires the Windows and Linux package builds and their artifact smoke checks. Release signing runs in the `release-signing` environment. Live provider and dependency advisory checks remain in the broader local audit, where feed and provider failures have their own results.

The Flutter gate runs all tests in the software renderer and retains the original Flutter exit code and `flutter-machine.jsonl`. Phase 3.3 reproduced these three golden assertions byte for byte before and after the code change. Each exception applies only to the same test file, test name and mismatch with an exact SHA-256 match for both freshly produced PNGs. The runner records each match and keeps its two images in both `task gate` and `task audit`. Only `task gate` accepts these matches. `task audit` keeps Flutter's failing exit code for strict pixel comparison. Changed images, additional errors, unrelated test failures, and interrupted test runs fail the gate. The gate preserves the reference images. [Phase 3.3 golden evidence](AUDIT_REPORT.md#phase-33--parallel-desktop-update-handoff-validation)

| Suite | Test | Known PNG difference |
| --- | --- | --- |
| `test/goldens/media_detail_view_golden_test.dart` | `media_detail_view golden` | `media_detail_view.png`, 102,292 pixels |
| `test/goldens/view_screenshots_test.dart` | `golden 09_settings_import` | `09_settings_import.png`, 537,248 pixels |
| `test/goldens/view_screenshots_test.dart` | `golden 10_media_detail_view` | `10_media_detail_view.png`, 756 pixels |

## Build and recover local artifacts

Run `bash ./build.sh` on each target OS. Use Git Bash on Windows. The script reads `VERSION` unless the environment or an explicit `--version X.Y.Z` overrides it. Use `--dist-dir=<fresh-directory>` to isolate the output. Release automation builds in clean checkouts and supplies the selected version to both Flutter and .NET. Run `dart run scripts/smoke_test_artifact.dart dist/Tsundoku-Portable/Tsundoku` on the result. For a custom destination, substitute that directory for `dist`.

The build reserves `.tsundoku-build` inside the destination. It checks the Flutter runtime, exports the schema from a private JIT host, publishes NativeAOT separately and compares OpenAPI. Linux assembles and validates the AppImage from the staged inputs before either artifact is promoted. The tool and runtime downloads must match their pinned digests. The portable root and `ui/` may contain local state. Build-owned paths include the executable, runtime libraries, published resources, OpenAPI, generated Flutter assets and Linux launchers. Keep personal files out of `lib/`, `ui/lib/`, `ui/data/` and generated resources. Never zip a used portable installation for release.

A caught failure reverses the shipped file moves. A reader can see intermediate files during promotion, so stop local consumers first. An interrupted or failed rollback can leave `.tsundoku-build/previous/`. A second build refuses that destination. Confirm all writers have stopped, preserve the entire staging tree and compare installed files with the saved payload before recovery. If ownership is uncertain, build to a fresh destination and retain the original. The installed updater and backup journals remain separate.

Release jobs require the platform ZIPs, Linux AppImage and OpenAPI. The signing environment adds three detached signatures when configured. Without a key, automatic installation stays unavailable. Existing release tags are refused. [GitHub CLI](https://cli.github.com/manual/gh_release_create) uploads the files to a new draft before publication. After a failed upload, inspect any unpublished draft before retrying. Never replace a live release in place. Run `python -B -m unittest discover -s scripts -p 'test_*publication.py'` to exercise local promotion and the publication command without contacting GitHub.

## Verify SQLite ownership and paging

Use a fresh library. Follow the [connection and fixture rules](SQLITE_PERSISTENCE.md) and run the following from the checkout root.

```sh
dotnet test MediaTracker.Tests -c Release --filter "FullyQualifiedName~SqliteSchemaCompatibilityTests|FullyQualifiedName~CrudHandlersTests|FullyQualifiedName~DatabaseFieldPreservationTests|FullyQualifiedName~CategoryFilteringTests|FullyQualifiedName~GetMediaListHandlerTests"
```

Check per-file WAL selection, direct and repository reopens, rejection of newer databases, foreign key enforcement after seeding, and totals across category and search filters. Repeat the [native storage](#verify-the-published-nativeaot-statistics-path) and [package recovery](#portable-package-recovery) probes with the actual packaged executable and separate evidence roots on each OS.

## Refresh generated sources

- Run `task i18n` after editing Slang or legacy locale JSON. It regenerates both sets of checked-in Dart files. The gate checks Slang by generating in a temporary directory with the locked generator, and checks legacy data with `generate_legacy_localization_data.dart --check`. Both compare translation values as well as file presence. The UI source guard separately checks localization usage and parity.
- Run `task openapi` to regenerate [`docs/openapi.json`](openapi.json) from the JIT Release exporter after changing the API contract or root `VERSION`. Documentation, audit and package exports each get their own temporary data root. The gate writes the export into its evidence directory and compares the full JSON structure. `build.sh` checks the same schema during package staging, allowing `info.version` to take the requested build version. OpenAPI tests cover the named import and update methods, response schemas and token alternatives. The API itself decides when token-free access is available.

## Verify server-profile isolation

The profile controller publishes the profile ID, canonical API base and effective credential
together. A change to any of them starts a new session. Returning to an earlier profile starts
another session. A label edit and an unchanged connection check keep the active session.
Explicit library reloads also clear data through a separate revision. Server-backed providers
and view continuations check that revision before publishing results. The navigator belongs
to the session. Device-local preferences belong to the outer provider scope.

Run the focused tests from `tsundoku-flutter`.

```text
flutter test --no-enable-impeller test/shared/api/server_connections_test.dart test/views/server_session_views_test.dart
```

The fixture uses barriers for delayed requests and synthetic tokens. It exercises statistics,
history, Calendar, media detail and same-session invalidation without a live provider.

## Verify media transactions and series progress

From a disposable checkout, run the focused SQLite tests and then publish the host's
Release NativeAOT artifact. Supply the `Tsundoku.exe` binary on Windows and `Tsundoku`
on Linux. The HTTP probe copies the artifact and creates its own isolated library.

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj --filter "FullyQualifiedName~MediaWriteTransactionTests"
dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r <rid> -o reports/native-<rid>
python -B scripts/verify_native_media_transactions.py reports/native-<rid>/<executable> reports/native-media-transactions
```

The probe injects failures with SQLite triggers, checks parent rows, season rows and
history, and restarts the server to inspect the resulting database through the API.
It also verifies the request order for first-episode promotion, Keep Status, and Undo.

Run the detail and library-card progress fixtures from `tsundoku-flutter`.

```text
flutter test --no-enable-impeller test/features/update-progress/progress_controller_test.dart test/views/media_detail_view_test.dart test/widgets/media-card/movie_tv_show_card_test.dart
```

The async barriers let tests hold a progress request while the widget navigates away or
the user invokes a second action. Run `task gate` from the repository root for full
deterministic coverage and the recorded Flutter golden policy.

## Tool responsibilities

| Tool | Evidence and scope |
| --- | --- |
| `inspect_code_smells.dart`, `audit_animations.dart` | Advisory C#/Dart source heuristics. The animation scan finds candidates for visual review. Use `flutter analyze` for analyzer diagnostics and Flutter profiling for actual frames. |
| `security_audit.dart` | NuGet advisories, OSV matches for exact public Pub packages in the lockfile, Flutter dependency drift, and a source secret heuristic. Each package-command attempt saves stdout, stderr, exit, duration and working directory. Identified connection failures get one retry. A timeout, unavailable feed, tool failure, or invalid result remains a failed gate. Pub SDK packages are outside feed coverage. No matches can include absent advisory data. [OSV batch API](https://google.github.io/osv.dev/post-v1-querybatch/) |
| `parse_backend_coverage.dart`, `parse_frontend_coverage.dart` | Coverlet Cobertura and Flutter LCOV. The collector instruments `Tsundoku`; the backend parser deduplicates line hits by file and reports collector branch totals separately. LCOV is limited to instrumented app files, with unavailable branch/function metrics left unset. Coverage is not a measure of whole-repository test quality. |
| `run_benchmarks.dart` | BenchmarkDotNet `ShortRunJob` on Release CoreCLR. Mean time per operation, managed allocations per operation and GC collections per 1,000 operations. Budget failures and missing results return nonzero. `--skip-run <artifacts-dir>` parses an explicitly selected historical export. |
| `measure_memory.dart` | One isolated Release server, with OS working-set/private samples before load, during successful/failed request loops, and after trim. A portable binary takes precedence over the Release CoreCLR DLL. The selected path is recorded. |
| `measure_api_payloads.dart` | An isolated 500-row fixture. Identity-body size, offline gzip estimate, actual Brotli response bytes when available, and median client-observed latency from three samples after a warmup. A cross-route mean of medians is labelled as such. |
| `stress_test.dart --count=500` | Separate seeded server API latency distribution, page requests and cover HTTP status, plus SQLite fixture integrity. The runner stops the fixture server and removes its data directory while retaining the measurements and shared synthetic cover pool. Spacing requests does not invalidate server caches. The fixed offset requests can include empty pages. Their timings do not measure frame rendering, smoothness or image decode. |
| `profile_backend.dart` | Release CoreCLR EventPipe capture and concurrent HTTP workload. Retains raw Speedscope and counter files with exporter units. Optional `--gcdump` captures a separate heap snapshot. NativeAOT production flags disable EventSource/Metrics. |
| `verify_native_storage.py <published binary> <server-log>` | Copies the executable and native libraries into a disposable directory. Checks the complete basic statistics JSON contract for empty, partial, mixed, filtered and franchise-grouped libraries, then exercises advanced and taste statistics, alternative titles, three offline imports and legacy genre cleanup. Requires HTTP 204 shutdown and process exit 0. Keeps only the supplied log. |
| `verify_native_backup.py <published binary> <log-directory>` | Boots isolated published servers, verifies export checksums and SQLite consistency, kills processes during backup and restore, and restarts the server to check rollback and retry. The full audit runs it as `native-backup-recovery`. |
| `verify_native_sqlite_schema.py <published binary> <log-directory>` | Tests supported historical and current schema startup, interrupted migration retry, byte preservation for rejected databases and committed WAL payloads, and rejection of incompatible restores. The probe builds its own temporary fixtures. |
| `smoke_test_artifact.dart <portable executable>` | Fresh headless startup, selected API routes, packaged Flutter executable and AOT snapshot (`ui/data/app.so` on Windows, `ui/lib/libapp.so` on Linux), OpenAPI contract, server log and graceful exit. Run a desktop session separately to confirm the client opens and reaches the API. |
| `seed_dev_db.dart`, `capture_docs_screenshots.dart` | Synthetic demo fixtures and documentation captures. Seeding requires a new or empty destination and does not discover installed libraries. The rich fixture still depends on public metadata and image sites. Captures are staged and verified before updating the selected output directory. The screenshot suite explicitly skips without a fixture URL and output directory. |
| `inspect_sqlite_health.dart <fixture>`, `extract_offline_genres.dart <fixture>` | Explicit read-only fixture diagnostics. Health checks inspect all integrity results and report free pages. These commands do not checkpoint the WAL. `sqlite_ffi.dart` supplies the SQLite binding. |
| `ai_ui_review.dart <synthetic-screenshots-dir>` | Optional review sends the supplied images to Gemini. Run only with explicit authorization and synthetic inputs. It is not part of baseline verification. |
| `release_notes.py`, `test_release_notes.py`, `test_audit_tooling.py` | Release narrative parsing and isolated regression checks for audit error handling and measurements. Run `python -m unittest discover -s scripts -p 'test_*.py'`. |

## Measurement definitions

- **Working set** is resident physical memory (RSS on Unix). It can contain shared pages. **Private committed memory** on Windows reflects private process commit. On Linux the optional script metric is **resident private pages**, the sum of `Private_Clean` and `Private_Dirty` from `smaps_rollup`. Compare these private metrics only on the same OS. Sizes labelled MiB use 1,048,576 bytes.
- The trim endpoint's `gcHeapMb` is the managed allocation estimate from `GC.GetTotalMemory`, reported in MiB. It excludes native memory, mmap regions and unmanaged image/code buffers. The trim samples are captured around a deliberate mutation of process state. Idle and active working-set samples use the OS and remain separate from them.
- Fresh-process startup measures launch to the first successful loopback API response on an empty fixture. It includes process launch, initialization and polling resolution. It does not assert a cold OS cache. For warm startup, stop and restart the exact same binary against the same seeded fixture and time a new process separately. A warm HTTP request within an existing process measures a different operation.
- Time a Release binary and record which runtime was used. Flutter tests, debug traces, CoreCLR benchmarks and a NativeAOT portable binary have different costs. A mean, median and percentile describe different sample statistics. The default endpoint probe has three timed samples per route. The Calendar-only mode runs three rounds of 30 with five warmups each. The stress and profile tools keep their sample counts explicit. Report failed requests separately and compare only equivalent fixture, hardware, runtime and workload conditions.
- The memory and HTTP scripts measure the server. They exclude the Flutter process, GPU and whole-system footprint. A future paired client/server session must sample each process separately, record startup and idle phases, and account for shared pages before reporting combined physical use. Summing working sets can double-count pages.

Use a disposable local fixture for every mutable run. A directory name, a helper's “development” label, or a historical audit report is insufficient evidence that a database is safe to open.

## Verify the published NativeAOT statistics path

Run on each target OS in a disposable checkout. Set the RID and executable filename for the host. A Debug `dotnet test` run checks aggregation logic on CoreCLR. The separate probe starts the published executable over HTTP and can catch code generation failures specific to NativeAOT.

| Host | RID | Executable |
| --- | --- | --- |
| Windows x64 | `win-x64` | `Tsundoku.exe` |
| Linux x64 | `linux-x64` | `Tsundoku` |

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid>
python scripts/verify_native_storage.py reports/native-<rid>/<executable> reports/native-<rid>-server.log
```

Leave restore enabled on publish so it resolves dependencies for the Release RID. Check for `Generating native code` and the executable in the output directory. In the full audit, the same probe runs in the `native-storage-json` gate using the packaged server or the standalone NativeAOT fallback. The probe creates and deletes its own SQLite fixture. For Dapper dispatch investigations, use `-p:EmitCompilerGeneratedFiles=true -p:CompilerGeneratedFilesOutputPath=<absolute-evidence-path>` on a Release rebuild and inspect the generated `InterceptsLocation` entries. Use `-p:TrimmerSingleWarn=false` on publish when individual dependency warnings are needed.

## Verify settings ownership

Review the [settings matrix](SETTINGS_OWNERSHIP.md) when adding a writer. Keep device preferences, profile credentials, server JSONC and SQLite projections distinct.

Run from the root, with temporary storage inside the registered fixture. Run the Flutter commands from `tsundoku-flutter`.

```sh
dotnet test MediaTracker.Tests --filter "Category!=LiveExternal&(FullyQualifiedName~Settings|FullyQualifiedName~ApiToken|FullyQualifiedName~StorageLock|FullyQualifiedName~Backup)"
flutter test --no-pub test/shared/utils/ui_settings_test.dart test/shared/utils/ui_settings_unified_test.dart test/shared/utils/settings_ordering_test.dart test/shared/utils/settings_publication_test.dart test/shared/api/server_connections_test.dart test/features/settings/reading_tab_test.dart test/features/settings/backup_tab_test.dart
```

Publish on each target OS. Substitute `win-x64` and `Tsundoku.exe` on Windows or `linux-x64` and `Tsundoku` on Linux. Use a fresh evidence path outside the temporary checkout.

```sh
dotnet publish MediaTracker.Server -c Release -r <rid> -p:TrimmerSingleWarn=false -o reports/native
python scripts/verify_native_settings.py reports/native/<executable> <evidence-directory>/settings-<rid>
```

The probe copies just the executable and native libraries and starts loopback servers with private data directories. It checks contention on another port, SQL rejection, simultaneous clients, invalid import, a watcher reload, two independent profiles, restart, backup and restore on the same installation, and SQLite integrity. A successful run must also complete API shutdown with zero exit for each serving process. Keep logs local. The temporary backup, token and encryption key never belong in the repository.

For a client restart check, use a throwaway preferences directory and two isolated servers. Set a device view and a provider preset on A, switch to B, change reading speed and switch back. Restart the client and both servers. Check the device view in both sessions, independent speeds, A's preset only on A, and the URL and profile tags of the mirror. Do not use a normal desktop profile for this check.

## Verify backup and restore

Publish a Release NativeAOT server on the target OS and run the backup probe. The supplied log directory must be outside any installed profile. The probe creates and deletes its own data, executable copy and archive fixtures.

```text
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj --filter "FullyQualifiedName~Backup"
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid>
python scripts/verify_native_backup.py reports/native-<rid>/<executable> reports/native-backup-<rid>
```

On a disposable Linux runner with mount privileges, set `TSUNDOKU_BACKUP_LOW_SPACE_PROBE=1` to cover actual write exhaustion during archive creation and low-space rejection before restore extraction. The probe mounts two 8 MiB tmpfs volumes within its temporary fixture, one at a time, and unmounts each in a `finally` block.

For schema compatibility, run `python -B scripts/verify_native_sqlite_schema.py <published-binary> <log-directory>`
on both targets. SQLite schema versions 0 through 9 are supported. Version 0 includes genuinely
unstamped and new databases. A newer committed schema fails before initialization or restore
installation. Keep the database and any sidecars together for a compatible release. SQLite can
recover its own hot rollback journal before it has a readable committed version. The package
rollback journal has a separate lifecycle.

### Operating a restore

- Upload the archive through Settings. HTTP 202 means the files passed validation and were staged. The current library serves until the server restarts. A second valid or invalid upload while a restore is pending returns HTTP 409.
- Restart the server using its normal desktop or service controls. Startup installs the staged library before opening SQLite or starting jobs. Check the startup log for `Backup restore committed`. The logged directory holds the previous library under `previous/`.
- A restart after an interrupted install rolls the previous library back before SQLite opens. The startup log records the rollback. If storage corruption, permissions or a filesystem failure prevent rollback, startup fails. Keep the whole `.restore-tracker.db` directory and the live data tree for recovery. Retry with the same data directory when the storage problem is fixed. Keep the previous database and its SQLite sidecars together when investigating a retained version.
- The previous generations and any crash-abandoned staging directories are kept for inspection. Factor their size into available storage. A same-device retained version aids rollback. Keep a separate offline ZIP to recover from physical disk loss. Encrypted provider credentials depend on the original installation's key file, which remains outside the ZIP.

## Repeat the Calendar gate

Wait until builds, tests and other benchmarks finish. Record host load, SDK/runtime and the UTC fixture date. Run `task api-payloads -- --calendar --server=<absolute Release binary or DLL>` once per runtime on the same host. Preserve each `reports/calendar-payloads.json` before the next run. The same 100 ms median gate applies to every round. The 500-row fixture is created and removed by the probe.

## Verify the Linux artifact

Use a Linux x64 runner or a disposable WSL2 distro, with the checkout and tool caches on a Linux filesystem. Install .NET 10, Flutter 3.50.1, Task, Python 3, GNU Make and the build dependencies listed in the [release workflow](../.github/workflows/release.yml). Add `xvfb`, `xauth`, and `xdotool` when checking the desktop without a physical display. The audit's bounded package subprocesses use the Linux `setsid` command from `util-linux`.

The desktop client also requires an active D-Bus session with an unlocked Secret Service such as GNOME Keyring. On a minimal virtual desktop, use `dbus-run-session` with a disposable keyring and verify it with `secret-tool` before starting Flutter. Xvfb provides the display and does not provide the keyring. [Linux secure storage requirements](https://pub.dev/documentation/flutter_secure_storage_linux/latest/)

In the disposable checkout, run `task audit -- --full` for the whole baseline. For targeted artifact validation after restoring dependencies, run the following commands.

```bash
bash ./build.sh --target linux
portable="$PWD/dist/Tsundoku-Portable"
test -x "$portable/Tsundoku" && test -x "$portable/ui/tsundoku_flutter"
test -s "$portable/ui/lib/libapp.so" && test -s "$portable/openapi.json"
ldd "$portable/Tsundoku"
ldd "$portable/ui/tsundoku_flutter"
dart run scripts/smoke_test_artifact.dart "$portable/Tsundoku"
python3 scripts/verify_native_storage.py "$portable/Tsundoku" reports/linux-native-storage.log
```

For the desktop check, start `Tsundoku --headless --host 127.0.0.1 --port <unused-port> --data-dir <new-fixture>` and launch `xvfb-run -a "$portable/ui/tsundoku_flutter" --url http://127.0.0.1:<unused-port>`. Record a visible window, successful requests from that client in the server log, SQLite `PRAGMA integrity_check`, and HTTP 204 plus zero process exit from `/api/system/shutdown`. Preserve `ldd` output and check for `not found`. Exercise `install-linux.sh`, `uninstall-linux.sh`, and `update-tsundoku.sh` only in the disposable account. The update script reads the account's default Tsundoku storage for its backup, so seed that location explicitly with synthetic data if verifying the backup behavior. A disposable runner without an active `tsundoku.service` exercises the update branch that leaves the service stopped.

## Repeat the security gates

Run the security and restore checks from a disposable checkout and keep synthetic data separate from any existing installation.

```text
dotnet test MediaTracker.Tests -c Debug --filter "Category!=LiveExternal"
dotnet test MediaTracker.Tests -c Debug --filter "Category=LiveExternal"
dotnet format --verify-no-changes
dart run scripts/security_audit.dart --reports-dir=reports/security
dotnet publish MediaTracker.Server -c Release -r <rid> -o reports/native-<rid> -p:TrimmerSingleWarn=false
python scripts/verify_native_storage.py reports/native-<rid>/<executable> reports/native-storage-<rid>.log
python scripts/verify_native_backup.py reports/native-<rid>/<executable> reports/native-backup-<rid>
```

Use `win-x64` and `Tsundoku.exe` on Windows. Use `linux-x64` and `Tsundoku` on a Linux host or Linux x64 WSL instance. The native storage test exercises authorization, revocation, rejection of disallowed image destinations and client log redaction before testing SQLite and statistics on a fresh process. The backup probe verifies archive, restart and rollback behavior against an independent fixture. For the portable bundle, also run `dart run scripts/smoke_test_artifact.dart <portable executable>`.

From `tsundoku-flutter`, run `flutter analyze` and `flutter test test/architecture test/shared/api/server_connections_test.dart test/shared/ui/tsundoku_image_test.dart test/features/settings/backup_tab_test.dart test/features/settings/update_tab_test.dart`. The localization guard and the release build should use the current generated slang resources.

Advisory queries report which versions they reached and flag unavailable lookups independently of drift. A clean result covers reported advisories within that dataset and run only. Signing regression tests use generated disposable keys. Hosted release verification requires a release with a matching detached signature and a public key provisioned separately. [Deployment and signing](../SECURITY.md), [Threat model and finding matrix](SECURITY_ASSESSMENT.md)

## Repeat the deployment gates

Use an isolated checkout and an isolated Docker engine or temporary VM. The nginx probe needs Python, nginx and OpenSSL. Run from a Linux account without root privileges. It starts nginx on ephemeral loopback ports, creates a disposable certificate and tokens, and removes fixture data after testing.

```bash
dotnet publish MediaTracker.Server -c Release -r linux-x64 -o reports/native-linux
python3 scripts/verify_remote_deployment.py reports/native-linux/Tsundoku reports/remote-probe
docker build -t tsundoku-fixture:phase3 .
python3 scripts/verify_container_deployment.py "$PWD" tsundoku-fixture:phase3
```

The container probe chooses its own project and volume, publishes an ephemeral loopback port, and destroys that project and volume after verification. It checks read-only root, UID, capabilities, health, backup and staged restore across a stop/start. Test a real bind-mount migration separately with an explicitly disposable volume snapshot. For remote ingress, use an exact trusted proxy and install a valid certificate for the configured hostname. [Remote deployment](REMOTE_DEPLOYMENT.md)

Use `dart run scripts/stress_test.dart --count=25000 --server=<isolated NativeAOT artifact>` to seed a repeatable workload. Cover fixtures are regular files in the disposable storage tree. Report request mix, row count, p95, failed requests, SQLite integrity and server working set separately. The stress run covers server API behavior. The [resource matrix](PRODUCTION_READINESS.md#resource-budgets) documents limits and the remaining workload boundaries.

On Linux, build and test desktop and AppImage separately from the native server. Use a disposable user and an isolated Secret Service session. Distinguish an Xvfb or virtual Wayland run from physical GPU and desktop-shell testing. Check FUSE startup separately from `APPIMAGE_EXTRACT_AND_RUN=1`, and exercise installer operations only on synthetic data. A passing package smoke checks the API and bundle structure. Desktop startup needs its own observation.

For Android, use an emulator and a physical test device when available. Run `flutter doctor -v`, `flutter devices`, and `flutter emulators` first. Use a test certificate trusted explicitly by the device, a second fixture profile, short-lived test tokens, a foreign cover URL and an Android document provider. Confirm revoked tokens fail on new requests. The Flutter widget tests cover part of the shared client logic and cannot verify Android trust store, secure storage or document-provider behavior.

## Repeat the rollout gates

### Stability

Build a Release NativeAOT artifact and run the following from the repository root with Python 3. On Windows, use `python` and the published `Tsundoku.exe` path. Each run requires a new output filename and creates its own local database, server process, token, covers, and temporary directory.

```bash
python3 scripts/verify_soak.py reports/native-linux/Tsundoku reports/soak-linux.jsonl \
  --seconds 7200 --sample-seconds 60 --rows 60
```

The default workload runs one cycle per second. It lists and searches the fixture library, writes progress, reads a stored cover and requests statistics. Advanced statistics run every 20 cycles. Offline IMDb reindexing runs about every 30 seconds and is checked through the job API. The final JSONL record checks the actual elapsed time, HTTP shutdown, process exit, at least one completed job and SQLite integrity. A missing summary indicates an unfinished or aborted run. The adjacent logs contain the fixture server and client diagnostics.

Pass `--client /path/to/portable/ui/tsundoku_flutter` to sample a desktop Flutter process independently. Run this in a dedicated OS account with private app configuration and keychain. Use a disposable Xvfb or Wayland session on a headless Linux runner. This launches the UI and keeps the API workload active. Interact with the UI or use a separate automation harness when measuring user activity such as repeated profile switching. Observe a window and client requests before calling the graphical workload verified.

The NativeAOT endpoint reports `GC.GetTotalMemory(false)` in MiB separately from working set. It estimates managed allocations without forcing a collection. Windows private commit and handles come from process counters. Linux RSS, descriptors and threads come from `/proc`, and private commit is unavailable in this probe. CPU is cumulative user and kernel time for each measured process. Divide its delta by wall time for the fraction of one logical CPU. Disk counters cover logical fixture file lengths. Inspect the server log for SQLite busy or locked errors and distinguish those observations from SQLite's internal successful lock activity. Job registry size differs from the number of managed tasks. Compare time series after warm-up, report the request rate and contention, and treat a plateau or short window as workload-specific evidence. The run exercises the local cover path and an offline provider. Live provider latency, external preview cache turnover, large collections and repeated client profile operations need separate runs.

### Verify dependencies and analyzer ownership

Use an isolated checkout for each build. Compare the resolved graphs and generated outputs before and after each dependency trial. Keep the same SDK versions and inspect the lockfile diff for unexpected version or source changes.

- **Server.** The server keeps FluentValidation core. `RegistrationGenerator` emits explicit scoped validators, and `AddFeatures` calls `AddGeneratedValidators`. Compare the target-specific compile, analyzer, build, runtime and native entries in `obj/project.assets.json` and the generated provider and validator registrations. Exercise the list endpoint with a blank name and a valid name, then smoke the published Windows and Linux executables.
- **Flutter.** Use `flutter pub deps --json` from `tsundoku-flutter`. Compare native plugin registrants and the dependency graph in `.flutter-plugins-dependencies` across platforms. The Slang CLI and the legacy generator own localization. Check both through `task gate`. An unused Dart import alone cannot establish that a plugin or bundled font can be removed.
- **Analyzer policy.** The repository [EditorConfig](../.editorconfig) applies to server, generator and tests. The SDK stage in [Dockerfile](../Dockerfile) copies it before publish. Keep the project-specific settings for nullable diagnostics, NativeAOT, trimming and request-delegate generation. When changing policy, compare effective Roslyn diagnostics for a source file in each project and rehearse the container publish and OpenAPI export. Keep `--no-launch-profile` on the SDK export command. The development profile adds a temporary loopback URL to the generated schema. Compare the exported JSON against the checked-in schema with `scripts/check_openapi.dart`.

Run the focused checks from the repository root before the full gate.

```sh
python -B -m unittest scripts.test_analyzer_policy
dotnet test MediaTracker.Tests -c Release --filter "FullyQualifiedName~CreateList_ResolvesValidatorAndRejectsBlankNames|FullyQualifiedName~HttpContractTests"
```

### NuGet advisories and drift

```text
dotnet sln MediaTracker.slnx list
dotnet restore MediaTracker.slnx --force-evaluate -p:NuGetAudit=true -p:NuGetAuditMode=all
dotnet package list --project MediaTracker.slnx --no-restore --include-transitive --format json --output-version 1
dotnet package list --project MediaTracker.slnx --no-restore --include-transitive --vulnerable --format json --output-version 1
dart run scripts/security_audit.dart --reports-dir=reports/dependency-audit
python scripts/test_audit_tooling.py
```

Check that the inventory and advisory response include each solution project. If the advisory command fails, preserve its exit and output and repeat for each project with the same arguments. A successful response for a subset leaves the solution gate open.

The audit records NuGet advisories and drift separately. Restore the solution before running it. Drift reads the SDK's resolved direct and transitive package inventory for all solution projects, then queries nuget.org's listed version metadata once per distinct ID. `possibleUpdates` compares the installed package with the latest publicly listed stable release. Compatibility, the project's allowable upgrade range, unlisted versions and private feeds are outside that result. A prerelease-only package and an unavailable or malformed response are reported separately. An unavailable package causes an incomplete drift result and a nonzero audit exit. [Package-list options](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-package-list), [NuGet metadata API](https://learn.microsoft.com/en-us/nuget/api/search-autocomplete-service-resource), [Transitive audit mode](https://learn.microsoft.com/en-us/dotnet/core/compatibility/sdk/10.0/nugetaudit-transitive-packages)

### Android runner

Use an isolated SDK root, Android user home and emulator, with the JDK version expected by the pinned Gradle toolchain. Install Android API 36, matching build tools, the NDK declared by the Flutter SDK, platform tools, and an API 36 x86_64 system image on an x64 runner. Allow Gradle to install the additional SDK platform versions declared by plugins after reviewing and accepting the corresponding SDK licenses in that runner. Use the Android SDK CLI’s documented package syntax for its version. The current CLI uses slash-separated SDK paths. Older SDK managers and `avdmanager create avd` use semicolon-separated identifiers. [Android SDK tooling](https://developer.android.com/tools)

```text
sdkmanager --install platforms/android-36 build-tools/36.0.0 ndk/28.2.13676358 platform-tools emulator system-images/android-36/google_apis/x86_64
avdmanager create avd --name tsundoku_rollout --package "system-images;android-36;google_apis;x86_64"
emulator -accel-check
emulator -avd tsundoku_rollout -no-snapshot -no-audio
```

From `tsundoku-flutter`, use the four-variable keystore configuration in the [signing procedure](../SECURITY.md#android-release-signing) with a disposable key. Run `flutter build apk --release --target-platform android-x64`, verify the APK with `apksigner verify --verbose --print-certs`, compare the output to the independently exported certificate fingerprint, then install it on the explicitly selected disposable emulator with `adb -s <serial> install build/app/outputs/flutter-apk/app-release.apk`. For debug-certificate fixtures, explicitly set `TSUNDOKU_ANDROID_FIXTURE_SIGNING=1`. A build without signing variables or the fixture opt-in produces an unsigned APK. For a physical ARM64 device, build for `android-arm64` and repeat the [remote deployment checklist](REMOTE_DEPLOYMENT.md#android-rollout-rehearsal).

For CargoKit builds from source, provision Rustup and the corresponding Android Rust target in the build environment. The verified Windows runner used stable rustc 1.100.1 and `x86_64-linux-android` with the project’s Android NDK. Record the Rust toolchain together with the JDK, Gradle and SDK versions.

On the Windows rollout runner, Kotlin reported that incremental cache entries were already registered for `desktop_drop` and `device_info_plus`. If reproduced, preserve the stack trace and retry in the disposable Gradle user home with `kotlin.incremental=false` in its `gradle.properties`. This compiles Kotlin from source each time. The separate `file_picker` 11.0.3 issue under AGP 9 with legacy Kotlin mode is handled in the Android root Gradle configuration while the dependency remains pinned. [Kotlin compilation and caches](https://kotlinlang.org/docs/gradle-compilation-and-caches.html), [file_picker upstream issue](https://github.com/vicajilau/flutter_file_picker/issues/2200)

### Portable package recovery

Publish the backend for the host runtime and run the native journal probe from a disposable profile.
The probe makes a fresh copy of the binary and isolated SQLite data for each case. Use the Windows
binary and `python` on Windows. The probe creates journal fixtures directly, so detached signature
and transfer checks are run separately through the managed updater regression suite.

```bash
dotnet publish MediaTracker.Server -c Release -r linux-x64 -o reports/native-linux -p:TrimmerSingleWarn=false
python3 scripts/verify_package_update.py reports/native-linux/Tsundoku reports/package-recovery --release-tag "v$(cat VERSION)"
dotnet test MediaTracker.Tests -c Release --filter 'FullyQualifiedName~PackageUpdateTransactionTests|FullyQualifiedName~UpdateServiceTests'
python3 scripts/verify_native_storage.py reports/native-linux/Tsundoku reports/storage-regression
python3 scripts/verify_native_backup.py reports/native-linux/Tsundoku reports/backup-regression
```

Ordinary startup retries an interrupted portable update. If the package executable cannot start,
close the supervisor and any candidate started by it first. From the portable install, run the
retained binary with `--tsundoku-package-recover`. Its path is
`.tsundoku-package-update/pending/previous/Tsundoku` on Linux and
`.tsundoku-package-update/worker.exe` on Windows. Start the regular launcher after recovery
returns zero. Retain the package journal on failure and use its error output to diagnose the
blocked file. Leave the separate library restore journal and the configured storage paths in place.

For AppImage recovery, use the canonical path of the installed image. The retained native worker
lives beside the image in a sidecar directory keyed by the SHA-256 of the filename. The worker
accepts the original image path even when that file is missing.

```bash
image="$(realpath -m -- /absolute/install/Tsundoku.AppImage)"
key="$(printf '%s' "${image##*/}" | sha256sum | cut -d ' ' -f1)"
"${image%/*}/.tsundoku-appimage-update-$key/worker" --tsundoku-package-recover "$image"
```

Start the normal image after recovery returns zero. Keep any `pending` directory and the
`last-failure.txt` diagnostic if recovery fails. Never move or delete the only retained image
to clear an error. For the first Phase 3.3 install on an older AppImage installation, use a
trusted manual installation before using [signed self-update](../SECURITY.md#release-signing). The earlier updater uses
its own replacement mechanism for that initial transition.

### Synthetic signed desktop rehearsal

Use separate, disposable source copies for the installed and candidate versions. Publish with
`-p:Version=0.9.0` for the installed fixture and `-p:Version=0.9.1` for the candidate, or choose
two other increasing stable versions. Use dedicated profiles, data directories, and build outputs.
On Windows, run the graphical fixture on a private desktop and use Flutter runner resources with
a disposable storage identity. On Linux, use a dedicated user and an isolated Secret Service session
for graphical tests. Run FUSE and extraction-mode AppImage cases separately.

In the installed fixture source copy only, place
`scripts/fixtures/Phase33ReleaseFixture.cs` in `MediaTracker.Server/` and insert
`Phase33ReleaseFixture.Configure(builder);` immediately before `builder.Build()` in `Program.cs`.
The helper serves predetermined release metadata and file streams from the fixture directory.
The installed fixture still checks the repository, tag, asset name, hash, and trusted RSA public
key through the normal updater. Build the candidate and any distributable artifact from source
without this transport override.

```bash
python3 scripts/prepare_signed_desktop_fixture.py ./Tsundoku.AppImage ./fixture-release \
  --asset-name Tsundoku.AppImage --tag v0.9.1
export TSUNDOKU_PHASE33_FIXTURE_ROOT="$PWD/fixture-release"
export TSUNDOKU_GITHUB_REPO=phase33-fixture/tsundoku
export TSUNDOKU_UPDATE_PUBLIC_KEY_FILE="$TSUNDOKU_PHASE33_FIXTURE_ROOT/trusted.pem"
export TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE=1
```

For Windows, give the script the candidate ZIP and `--asset-name Tsundoku-Windows-x64.zip`.
On a host where OpenSSL is outside PATH, pass its absolute path through `--openssl`. The script
generates a disposable private key, verifies the signature with a separate public-key file, and
discards the private key. Use fresh destinations for the `modified`, `corrupt-signature`,
`wrong-tag` and `wrong-asset` variants. Use an older tag for the downgrade case, and sign a
healthy package built with a different version to test post-launch version rejection.

Launch the installed fixture against a disposable database. Send
`POST /api/system/updates/apply` to its loopback server and observe
`GET /api/system/updates/progress`, the worker log, the running version, the new window,
and the library after each case. Record the PID and a filesystem observation before killing a
process. To interrupt a fixture transfer deterministically, create an empty `pause-transfer` file
in the fixture release directory. The test transport pauses after its first chunk. On restart,
verify the application's owned `.tsundoku-update-transfer/active` directory under the selected
data directory is removed, with no package journal published. A successful synthetic rehearsal
exercises local transport substitution and real signature validation. A hosted release with a
production trust anchor needs its own rehearsal.

Run the graphical Windows harness with the installed fixture server, its isolated Flutter
bundle, and a directory containing the signed release variants. Set the test runner's resource
`CompanyName` to `TsundokuPhase33Fixture` followed by a unique 32-character lowercase hex suffix. Use
that value for `--identity` and for both Windows Flutter bundles. The harness verifies the
resource before starting the process. Its `--require-graceful` flag sets the `exit_all` close
preference and requires zero exit codes from both old processes. `--timeout-ui` takes the
isolated Flutter bundle built before managed close support and verifies that the active
installation remains usable if that client refuses to close.
Pass `--exercise-trial-interruption` with a signed windowless fixture to kill the updater
after the candidate API starts and verify that an ordinary launch restores the previous
visible Flutter window and its saved profile.

```powershell
python -B scripts/verify_windows_update.py ./old/Tsundoku.exe ./fixture-ui ./signed ./evidence `
  --identity $fixtureIdentity --require-graceful --case signed-handoff --case failed-flutter
```

For Linux, build real Type 2 AppImages with the pinned tools and `AppRun` from `build.sh`.
The installed image uses the fixture release transport. The candidate uses the regular server.
Build the failing candidate with a disposable launcher that exits nonzero, or use a Flutter
runner that stays alive without mapping a window to exercise the desktop readiness deadline.
Use the `--desktop` flag under a graphical session with an isolated user profile. The FUSE
run checks the runtime's actual mount in `/proc` and needs a working `/dev/fuse`. The
extraction-mode run checks the runtime's temporary AppDir.
Use `--expect-private-extraction --check-original-tmpdir` for the extraction-mode graphical
rehearsal. This checks the private cache permissions, the restored temporary location in
the server process and its live desktop activation socket.

```bash
python3 -B scripts/verify_appimage_update.py old.AppImage new.AppImage broken.AppImage evidence/extract
python3 -B scripts/verify_appimage_update.py old.AppImage new.AppImage broken.AppImage evidence/fuse --fuse
```

Supply `--cross-fs` with a disposable directory on a second filesystem and `--low-space`
with a dedicated bounded installation filesystem. The harness verifies that the cross-filesystem
case spans two devices. To pause a specific replacement or rollback rename, compile
`scripts/fixtures/AppImageRenameFault.c` as a shared library and pass it with `--rename-fixture`.
The preload shim is a test fixture and is excluded from distributed packages.

## Verify jobs and import

Review the [queue and import contracts](JOBS_AND_IMPORT.md) before changing an admission caller, parser, merge rule or dump writer. Use a clean registered checkout with its own temporary directory. Never run these probes against an installed profile or point them at a user dump.

Run focused tests from the root, then switch to `tsundoku-flutter` for client tests. On local Windows with BuildMgr, prefix each build, test, publish or gate command in PowerShell with `& "$env:LOCALAPPDATA/BuildMgr/buildmgr.exe" run --agent codex` in the relevant project directory. Keep setup separate and launch the gate once through the manager.

```sh
dotnet test MediaTracker.Tests --filter "Category!=LiveExternal&(FullyQualifiedName~Job|FullyQualifiedName~Import|FullyQualifiedName~Parser|FullyQualifiedName~SocialLibDump|FullyQualifiedName~Backup)"
dotnet test MediaTracker.Tests --filter "Category!=LiveExternal&(FullyQualifiedName~PendingMatchesTests|FullyQualifiedName~UpdateServiceTests)"
cd tsundoku-flutter
flutter test --no-pub test/shared/api/jobs_client_test.dart test/widgets/layout/activity_dropdown_test.dart test/widgets/layout/background_jobs_modal_test.dart test/features/import-media test/features/settings/import_tab_test.dart test/shared/api/server_connections_test.dart test/views/server_session_views_test.dart
```

Check these orderings when reviewing failures. The tests use controlled completions so increasing a timeout cannot repair a lost update.

- In `jobs_client_test.dart`, keep SSE quiet and complete each HTTP snapshot after the next two-second tick. The job must still be running beyond its 70-second safety timeout. Also check reversed completion, newer SSE events, failure and retry, profile reset, terminal eviction and cancellation of the periodic timer.
- In `MediaJobAdmissionTests`, pause the first cancellation before database cleanup. Admit the same ID in the other lane and write its new title and `Syncing` on a second SQLite connection. Resume cleanup. Both fields must survive until the final owner releases the row. `BatchImportEnrichmentTests` also cancels inside the job bodies. In `PendingMatchesTests`, use the admission clock to cancel an older job after the new choice commits and before it enters the queue. Verify that rejection and an interrupted enqueue both release the claim without erasing the choice.
- In `UpdateServiceTests`, cancel before reservation, block scope creation and issue a duplicate, then release the barrier into each injected failure. Await the tracked operation. Verify a reported failure, a fresh reservation on retry and exactly one new transfer attempt. These tests use an ephemeral key and a fake HTTP handler. They stop before package installation.

Check a published Release server on each OS. Use `win-x64` and `Tsundoku.exe` on Windows, `linux-x64` and `Tsundoku` on Linux. Use a fresh directory per check outside the checkout for evidence.

```sh
dotnet publish MediaTracker.Server -c Release -r <rid> -p:TrimmerSingleWarn=false -o reports/native
python scripts/verify_native_jobs_import.py reports/native/<executable> <evidence-directory>/jobs-import-<rid>
python scripts/verify_native_backup.py reports/native/<executable> <evidence-directory>/backup-<rid>
python scripts/verify_native_media_transactions.py reports/native/<executable> <evidence-directory>/transactions-<rid>
python scripts/verify_native_settings.py reports/native/<executable> <evidence-directory>/settings-<rid>
```

The jobs and import probe starts a private loopback server and enables offline mode. It holds an exclusive lock on a synthetic offline provider database while the library remains writable. One manual job runs, 30 wait and the next request must return 429. Cancelling a queued job frees a slot. Queue and cancel the running title three more times. Check that the row stays `Syncing` after each cancellation. Match terminal SSE events by job ID as well as media ID and verify no syncing flags remain after the final owner finishes.

A synthetic Goodreads preview selects one book. A temporary SQLite trigger rejects list membership and the probe checks that no media or list survived. It drops the trigger, retries, verifies duplicate handling and cancels a second queued enrichment without losing its committed book. It restarts the server and checks SQLite integrity, foreign keys and shutdown. The optional `--before` argument is for the original `1f3e2421` binary only. It expects unbounded admission and a partial import after the injected failure.

Finish with `task gate` from the root. Preserve the runner report, logs and measurement fixtures. Do not refresh golden images.
