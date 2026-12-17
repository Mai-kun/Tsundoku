# Phase 5.5 · Stability and resource ownership

[Phase 5.4](IDLE_RUNTIME.md) reported a director HTTP 500 and repeated reads after hidden job events. Two agents worked from `b446b835`. Integration `416ca361` includes the server correction `74a614bf`, Home changes `9557ec0e` and prefetch lifetime fix `fc4d039b`. [Replay instructions](TESTS_AND_AUDIT_GUIDE.md#phase-55-replay) cover the external scripts, time series and validity notes.

## A · Creator statistics and server lifetime

The Dapper conversion at `2d6f3dde` queried `Movie_Director`, although schema v9 and both write paths use `Director`. Two new controls reproduced the SQLite missing-column error on fresh empty and populated databases. The author control passed. Correcting just the movie predicate preserved the exact bound credit, including commas and apostrophes. Repeated names aggregate across films. The tests check case, missing credits, tied recommendations, current-item exclusion, scores, statuses and book/manga authors. Dapper.AOT, serialization and the database schema stayed unchanged. All 62 focused tests passed. Both published servers returned 200 and the expected creator results in each cycle.

Job history retains at most 64 terminal entries for five seconds. Workers release cancellation sources and scopes on exit. Stream disposal unregisters the reader. A five-second wait plus a margin allowed each check to verify an empty registry. Open database files can reflect physical pooling. Versioned page entries can live for ten minutes and await a sweep. There is no global byte cap on those entries. Review of the worker, provider, watcher, backup and diagnostic lifetimes found no additional correction supported by these runs. Offline tests exclude external provider traffic.

## B · Library invalidation and expired details

Progress and terminal transitions can each launch a grouped-card pass and a member pass. Both projections serve search and Home. An identical SSE or polling update does not advance the version twice. The import panel was closed. Pending-match reconciliation has separate endpoints. A controlled test delivered progress and terminal events to the real shell with a fixed 7,000-card, 10,000-member adapter. Three runs per arm gave identical counts. Completion went from 68 to 34 page requests. With the third member page held, cancellation went from 51 to 34. Home now marks data stale immediately but waits for a show or terminal event before reloading on hidden or paused progress. Visible progress and explicit mutations remain immediate. Session replacement cancels obsolete work.

The separate Windows Release check counted all logged media page requests around each transition, including aborted requests. Values are median [range] of three runs per client against the corrected server. Each started with the same 34-page library. Inserting new titles takes both projections over a page boundary. A complete refresh then needs 15 + 21 pages. The extra request on minimized cancellation returned 499 as a newer cancellation superseded it.

| Windows action | 5.4 completion | 5.5 completion | 5.4 cancellation | 5.5 cancellation |
|---|---:|---:|---:|---:|
| Minimize | 71 [65–72] | 36 [36–36] | 51 [51–51] | 37 [37–37] |
| Direct SW_HIDE | 68 [64–70] | 62 [60–62] | 51 [51–52] | 51 [51–52] |

On the isolated desktop Flutter reported hidden on minimize. Direct SW_HIDE left the lifecycle unset or resumed. The latter path still performs intermediate reads. Timing determines how many pages finish before cancellation. Other host builds were active during some short functional probes. No latency or SW_HIDE gain is inferred. Treating every inactive window as hidden would also delay valid updates in visible windows. Tray close exits the client here. Physical notification-area interaction remains unverified. See the [subsequent Windows runner checks](AUDIT_REPORT.md#phase-6-maintenance-and-reliability) for the direct-hide correction.

Five-minute prefetch entries were only removed on same-key lookup, invalidation or reset. With six batches of 100 distinct IDs spaced six simulated minutes apart, the cache retained 100 → 600 entries before and 100 per batch after, in three runs each. New insertions now sweep expired values at most once per TTL. They preserve in-flight work, fresh values and the inclusive boundary. A quiet cache can retain its last entries until reuse. These counts establish release of references, without a measured byte saving. No image budget, forced collection or periodic cleanup was added.

A separate 10k Windows Profile probe observed six detail round trips, restore after import and cancellation, four profile round trips and a server restart. Each return found the new title only in its owning index. Dart heap was 58.7 MiB on Home, 59.3 after the sixth detail return and 76.1 at the final ten-second check. The four returns to the original profile sampled 87.4, 86.0, 91.2 and 90.5 MiB. Image cache bytes rose from 32,400,000 to 47,520,000. External heap counters were below 26 KiB at both endpoints. No application-zone periodic timer or transient callback was active at the final sample. These few readings cannot explain the earlier 1k anomaly or predict Release memory. A wheel message did not move the isolated grid. A second probe verified a 644-pixel offset from a scrollbar track click.

## Integrated Release workloads

Windows 11 Pro 26300, Ryzen 5 2600 (12 logical processors), 16 GiB. Windows NativeAOT came from `74a614bf` with the same server tree as integration. Windows Flutter and both Linux Release artifacts came from `416ca361`. The control reused the Phase 5.4 Release client. A private Win32 desktop, disposable profiles and loopback servers isolated the workload. WSL2 ran the Linux x64 server headless. Both started from the identical 25,899,008-byte database with 10,000 titles, 8,000 seasons, 10,000 events and 1,000 franchises. Each cycle created two titles, edited one, recorded progress, checked creator and basic statistics, search, grouped pagination and concurrent reads, committed four offline items and checked two independent SSE readers. Every fourth cycle starting at one added 65 committed items and cancelled the queued and running follow-up work. Every fifth cycle verified a backup ZIP. Cancellation preserves the committed titles.

| Observations | Windows client + server | Linux server under WSL2 |
|---|---:|---:|
| Monotonic seconds / cycles / samples | 3,540 / 30 / 355 | 1,800 / 20 / 181 |
| Successful scripted HTTP calls | 1,480 / 1,480 | 973 / 973 |
| Completed / cancelled follow-ups | 30 / 16 | 20 / 10 |
| SSE readers / messages received | 76 / 571 | 50 / 376 |
| Backups verified / final primary titles | 6 / 10,700 | 4 / 10,445 |
| Integrity checks / foreign key violations | 9 / 0 | 5 / 0 |
| Server shutdown ms / exit | 537 / 0 | 820 / 0 |

All readers saw the expected terminal states. The empty registry checks passed after each batch, with zero jobs in all 81 Windows and 42 Linux telemetry samples. The counts above exclude the UI and SSE handshakes from scripted HTTP totals. In the separate primary Windows request log, 6 of 3,820 entries were client-aborted media requests (499). Other entries were 2xx. No unexpected HTTP 500, stalled operation or process crash occurred. Internal subscriber counts are unavailable. These checks cover delivery, reader teardown and observed handles.

Windows exercised Home, scrolling, TV, search and return from detail. Each of 30 search selections triggered a detail request. Fifteen restores each from minimize and direct hide took 122 [87–541] and 62 [61–78] ms to a responsive window message, including polling. Display timing was not measured. On cycles 10 and 20 the client closed, reopened with a second synthetic profile, reconnected after that server restarted and returned to the primary profile. Both secondary databases ended at 10,004 titles with no FK failures. All five clients exited zero. Median close time was 488 [286–1,612] ms. The primary server stayed alive.

### Time series

MiB, sampled start → end with sampled maximum in parentheses. Windows private is committed memory. Linux private is resident clean plus dirty private pages. RSS is working set on Windows. The pair sums the primary server and currently open client, so shared pages can count twice. CPU is the delta over the sampled window, summed across client lifetimes. Short-lived secondary backends are excluded. The initial Windows sample follows library loading.

| Process | Private | RSS | CPU s | Handles or FDs [range] | Threads [range] |
|---|---:|---:|---:|---:|---:|
| Windows server | 99 → 647 (695) | 137 → 655 (699) | 209.6 | 328 [288–398] | 12 [9–22] |
| Flutter Release | 400 → 470 (744) | 241 → 266 (291) | 544.8 | 730 [690–797] | 54 [52–66] |
| Windows pair | 498 → 1,117 (1,387) | 378 → 920 (948) | 754.4 | — | — |
| Linux server | 72 → 291 (311) | 80 → 306 (326) | 74.0 | 19 [19–22] | 13 [11–17] |

Handle and thread figures are medians across samples. OS high-water RSS reached 701 MiB for the Windows server, 305 for the client and 378 for Linux. The managed heap telemetry range was 40–484 MB on Windows and 8–207 MB on Linux. Idle intervals wholly inside one settled cycle used a median 0.63% of one core for the pair and 0.50% for Linux, including observation overhead. Process read/write counters reached 13,114/181 MiB on the Windows server and 77/140 MiB of Linux storage I/O. The OS counters measure different events. Windows host CPU was 46% [23–99%] with disk pressure warnings. WSL guest monotonic time spanned 1,800 seconds while epoch timestamps spanned 1,902. The longest sample gaps were 12.4 and 10.1 monotonic seconds respectively. Avoid cross-host speed comparisons.

Matched cycles 7–9, 17–19 and 27–29 gave median settled server private commit of 625, 628 and 651 MiB. Client medians were 634, 526 and 571 MiB across three processes. Server handles were 325, 326 and 325, client handles 725, 723 and 724. Median SQLite file handles were 16 each time. The existing server close-window trim ran at the first two profile changes. Treat the subsequent drops separately from normal idle retention. Server commit rose during each block as the library changed. No specific unbounded owner was established from that pattern. Linux five-cycle settled medians were 226, 254, 233 and 239 MiB private resident with 19 FDs and five SQLite files in every block. Neither run establishes indefinite stability.

## Verification and roadmap

Both agent branches passed focused checks (62 backend, 41 final Flutter). Excluded controls include a desktop observer missing a helper, six widget harness failures corrected before the final focused run, and a WSL publish with an incorrectly split MSBuild option. The corrected publish retained two-worker limits. The existing NativeAOT Serilog IL2104 and FluentValidation IL3053 warnings remain. Linux Flutter Release built successfully. No soak was discarded or repeated.

All 20 integrated `task gate` stages passed under the existing policy. Backend results were 997 passes and two Linux-only AppImage skips on Windows. Flutter analysis was clean. The raw Flutter suite exited 1 with 1,534 passes, one documentation screenshot skip and three differences (`media_detail_view`, `09_settings_import`, `10_media_detail_view`). All 12 comparison images matched Phase 5.4 byte for byte. No goldens changed. The gate included 12 architecture checks, 53 Python tests, coverage, formatting, localization and OpenAPI freshness.

| BuildMgr Balanced stage | FIFO s | Admission s | Managed s |
|---|---:|---:|---:|
| Windows NativeAOT | 0.008 | 0.771 | 333.33 |
| Windows Flutter Release | 0.584 | 0.764 | 576.48 |
| Linux NativeAOT | 1.322 | 0.778 | 541.72 |
| Windows Flutter Profile | 118.907 | 0.764 | 359.65 |
| Linux Flutter Release | 5.239 | 0.832 | 425.15 |
| Linux workload | 136.878 | 0.766 | 1,929.64 |
| Windows workload | 109.761 | 1.546 | 3,569.02 |
| Integrated gate | 33.110 | 0.777 | 3,237.06 |

Managed time includes all child work. Flutter reported 571.9 s and 350.4 s for the Windows Release and Profile builds. The gate's .NET Release build took 581.1 s. Other compiler-only durations are unavailable. Windows used .NET SDK 10.0.405, Flutter 3.50.1 and Dart 3.14.0. See `H:/Projects/tsu55-b446-01` for hashes, command logs, agent reports, `i/baseline-bea02d9b`, raw samples and the cleanup manifest.

This closes the planned implementation batch. Retain the Phase 4.3 crash procedure if the intermittent Windows error recurs. Successful runs leave its cause unresolved. Physical tray interaction, direct-hide lifecycle delivery, the historical golden differences, the 1k Profile anomaly and native Linux desktop/GPU behavior remain open. No further runtime policy change is justified by these samples.
