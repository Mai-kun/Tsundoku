# Phase 5.4 · Idle runtime resources

[Phase 5.3](FLUTTER_RENDERING.md) addressed redundant frame scheduling after the last job. This phase examined what happens while the server waits, while work is active, and when a client goes away. The server and Flutter fixes change the lifetime of specific resources. Required synchronization, notifications, queue limits, image budgets and memory policy are unchanged.

## What changed

| Case | 5.3 | 5.4 | Evidence |
|---|---:|---:|---|
| Timestamp reads before the expiry loop parks | 502 | 2 | Controlled staggered completion |
| SQLite connection held on entry to a token-authenticated stream | 1 | 0 | Middleware test with pooling disabled |
| Open handles to tracker.db with eight authenticated streams | 8 [8–8] | 2 [2–2] | Published Windows servers at 10k |
| Total server handles in that case | 246 [244–248] | 230 [227–234] | Same three paired trials |
| Idle job reconciliation ticks in one simulated minute | 6 | 0 | Connected, no work |
| Extra idle job snapshot requests in that minute | 0 | 0 | Initial request excluded |
| Job snapshot requests during one simulated minute of fast polling | 36 | 30 | Initial requests excluded |

**Agent A.** The worker lanes already wait on channels. The issue at completion was a positive delay below one millisecond truncating to zero. A test clock advanced one microsecond per timestamp read, with three completions at 0, 0.5 and 30 ms. Rounding the delay up lets the loop sleep between deadlines. Snapshots still enforce the five-second cutoff synchronously. The test isolates one interleaving and does not measure typical process CPU.

The authentication middleware previously retained a connection for the entire SSE request. A short scope now ends the token lookup before streaming. Ordinary endpoints still share their request scope. The token policy, last-use write and stream handshake are unchanged. In each fresh Windows process a local read token was primed, five subscriptions opened and closed, then a group grew from one to eight. Both versions started with two database file handles and kept two with one stream. At eight streams the old version opened six more database and six more WAL handles. The pool still held those files 600 ms after disconnection. Idle pooled connections and checked-out connections are different quantities. Only the latter were measured directly by the middleware test.

**Agent B.** The connected Flutter controller previously checked for active jobs every ten seconds. With an active two-second poll the two timers could request the same snapshot. The slow timer now starts when known work appears, stops on the last terminal event and yields to fast polling. Its first tick is ten seconds from activation. SSE remains connected, the fast loop retains its final check and newly discovered work reactivates reconciliation. Controlled time, a Dio adapter and a live stream verified the counts above, recovery after a 503, a missed terminal event and disposal.

The original disconnect path could also surface an uncaught Dio cancellation through the parser subscription's cleanup future. The client now invalidates the request identity first and handles only that request's own cancellation error. Both cancellation paths still run. Waiting for the subscription before cancelling the request stalled the standalone reproduction. It was rejected. An initial test harness omitted the locale preload in its external control. The corrected run included both controls, the isolated cancellation fix and the final controller.

| Commit | Scope |
|---|---|
| `0a983cb0` | Expiry timer and controlled-clock regression |
| `d145bad4` | Authenticated stream connection lifecycle and authorization tests |
| `59388537` | Cancellation handling, live and pending subscription teardown |
| `5e5f7a76` | Single active reconciliation timer and recovery tests |
| `6243c074` | Short-circuit the empty auto-refresh query and verify eligibility |

## Protocol

Windows 11 Pro build 26300, Ryzen 5 2600 with 12 logical processors, 16 GiB RAM, GTX 1660 SUPER, 1920 × 1080 at 144 Hz. Source baseline `ba0cb191`, previously verified Flutter Release `44adc6b8` with identical client tree. Candidate Windows NativeAOT `d145bad4` has the same server tree as integration `949149de`. The client was exported from that merge. Final server revision `cb7293e8` adds the schedule guard. Windows used .NET SDK 10.0.405, Flutter 3.50.1 and Dart 3.14.0. Exact SHAs, checksums, timings and registration records are in `H:/Projects/tsu54-ba0c-01`. See [replay instructions](TESTS_AND_AUDIT_GUIDE.md#phase-54-replay).

The deterministic [5.2](PAGINATION_MEMORY_STARTUP.md) generator produced 1,000 and 10,000 media, 800 and 8,000 seasons, one history row per item, a confirmed franchise per ten items, local covers and pending matches. Database sizes were 2,772,992 and 25,899,008 bytes. Each launch used a copy of the same pristine database, redirected profile directories, loopback and offline mode. The runs used a private Windows desktop. A short control launch checked the workflow before recording the observation windows. Comparisons use medians [ranges] for three trials and identify single observations separately.

## Windows Release observations before the final SQL change

The measurements below isolate the first four changes at `949149de`. The client is identical in the final tree. A separate headless comparison below checks the last server change. CPU is accumulated process time in milliseconds over approximately 60 seconds. Divide by 600 for approximate percent of one logical CPU. Private commit and resident working set are endpoint MiB. Component medians need not sum to the median total. Summed working sets may double count shared pages.

| Fresh Home, 10k × 3 | CPU before → after | Private before → after | Resident before → after |
|---|---|---|---|
| Server | 63 [47–78] → 47 [16–47] | 123 [116–129] → 131 [126–133] | 162 [154–168] → 170 [165–172] |
| Flutter | 297 [281–422] → 297 [188–453] | 479 [415–489] → 395 [394–406] | 248 [247–253] → 245 [244–248] |
| Combined | 344 [344–500] → 344 [203–500] | 602 [530–618] → 526 [525–532] | 414 [402–416] → 415 [413–416] |

Combined median CPU was about 0.57% of one core in both versions. Allocation and collection timing can affect private commit. The difference in these endpoints does not establish a sustained saving. The 34-page threshold took 4,662 [4,561–4,830] → 4,624 [4,565–4,635] ms. Host load varied, with a 10 s initial launch in the separate 1k candidate walkthrough. No startup or process CPU speedup is inferred.

Single walkthroughs at each size and revision used seven consecutive windows. Each cell below shows CPU ms / private MiB. `i/windows.csv` includes the split at both sizes, resident memory, host load, sampled peaks, handles, threads, initial server heap telemetry and I/O.

| State | Combined 1k before → after | Combined 10k before → after | Server 10k after | Flutter 10k after |
|---|---|---|---|---|
| Empty queue, no client | 16 / 32 → 31 / 32 | 16 / 36 → 63 / 36 | 63 / 36 | — |
| Idle SSE only | 31 / 33 → 16 / 33 | 63 / 36 → 16 / 36 | 16 / 36 | — |
| Visible Home | 391 / 370 → 531 / 370 | 375 / 539 → 500 / 525 | 63 / 129 | 438 / 396 |
| Minimized | 609 / 369 → 234 / 369 | 469 / 538 → 281 / 524 | 16 / 129 | 266 / 395 |
| Hidden after import | 313 / 404 → 438 / 403 | 281 / 634 → 328 / 643 | 47 / 242 | 281 / 401 |
| Hidden after cancellation | 563 / 416 → 406 / 405 | 500 / 702 → 422 / 682 | 16 / 284 | 406 / 397 |
| Tray after close | 63 / 34 → 0 / 35 | 16 / 36 → 31 / 35 | 31 / 35 | — |

The hidden client stayed alive for a four-book offline import and cancellation of active and queued work. Invalidation still triggered library reads. Each 1k walkthrough logged a cancelled media request (HTTP 499) outside the idle windows. All 28 stabilized windows ended with empty job snapshots and no requests in the observed log. Logging excludes job streams and client logs. This cannot count all network traffic. Post-job memory includes recently used data. These short intervals cannot establish a leak or long-term stability.

**Restoration.** Three minimize and restore cycles at 10k gave a responding window in 25.8 [25.7–26.4] → 25.5 [25.5–25.7] ms, near the polling interval. Closing the window exited Flutter and left the local server running. At 10k the candidate server held 35 MiB private and 10 MiB resident after close. The existing close-time memory policy stayed in place. The private desktop lacked an Explorer tray icon. Calling the same launcher via `/api/system/open-ui` gave a visible window answering WM_NULL in 746 → 590 ms at 1k and 506 → 490 ms at 10k. The corresponding page thresholds were 2,179 → 1,140 and 4,105 → 4,109 ms. These are single observations. Explorer clicks and first paint remain unverified.

## Flutter Profile diagnostics

One instrumented candidate per size recorded no additional frame timings, active periodic timers in the application zone or outstanding transient callbacks across settled Home (11 s), detail (60 s) and minimized (11 s) samples. The 10k Profile detail minute used 359 ms of client CPU and 63 ms of server CPU. At 10k the Dart heap went from 58.43 to 58.21 MiB over three detail round trips. External memory was about 0.02 MiB at both endpoints and excludes engine resources. Cached images rose from 38 to 39. The second profile, disconnection, server restart and switch back left 85 entries (45.9 MB) and 58.46 MiB of heap. Reconnection showed transient frame activity. No evidence justified changing image retention, suspending the app or adjusting Activity Center again. The first diagnostic timed out waiting for an individual card. The replacement opened a loaded card through Home's callback. Profile values are separate from Release and do not quantify native GPU use.

Detail reads succeeded but the auxiliary director summary returned HTTP 500. Fresh controls reproduced the missing `Movie_Director` column on both revisions at both sizes. The schema contains `Director` and the author control returned 200. This pre-existing query needs a separate correction. Detail observations cover the degraded path.

## Scheduled refresh on the final server

A 60 s Profile detail observation showed 11,968,512 server read bytes at 10k. Even the no-client Release walkthroughs recorded 11,481,088 bytes on **both** servers. The worker first runs after 45 seconds and then hourly. SQLite combined the media-type and anime indexes and sorted candidates before the five-row limit. The limit did not bound work when no dates were due.

`6243c074` adds a single uncorrelated existence check on the existing covering schedule index in the same SQL statement and snapshot. The full eligibility check still runs whenever any date is due. There is no new index or additional round trip. The cadence, provider delay, eligibility and batch size are unchanged.

| SQLite 3.53.3 VM steps | 1k before → after | 10k before → after |
|---|---:|---:|
| Unscheduled | 3,041 → 18 | 30,041 → 18 |
| Future dates only | 3,041 → 22 | 30,041 → 22 |
| Sparse due dates | 3,078 → 3,088 | 30,184 → 30,194 |
| Dense due dates | 13,861 → 13,871 | 138,061 → 138,071 |

Three executions per case returned identical ordered IDs and step counts within each variant. The accepted version matched the original IDs in all 12 size and state combinations, including ties and stale disabled rows. A due date added ten instructions to the original query, even when the item was ineligible. An alternative using `IS TRUE` changed which tied rows made the batch. A conditional limit was more expensive than the accepted check. Neither shipped. The separate .NET tests exercise the production SQL, cutoff and exclusions.

Headless Windows Release compared `d145bad4` and `cb7293e8` in alternating order. Each fresh launch entered offline mode, verified the empty queue, settled for five seconds and then had no requests for 60 s. All eight processes shut down cleanly. At 1k one pair showed zero additional read bytes in both processes. At 10k every pair showed the read increment between observation seconds 39 and 42, consistent with the first sweep. Windows process I/O includes cached reads. Physical disk traffic is unknown.

| 10k, three pairs | Before guard | Final |
|---|---:|---:|
| Read bytes, all runs | 11,481,088 | 4,096 |
| Written bytes, all runs | 0 | 0 |
| CPU ms | 62.5 [46.9–93.8] | 31.3 [15.6–31.3] |
| Mean CPU, % of one logical core | 0.104 [0.078–0.156] | 0.052 [0.026–0.052] |
| Private MiB | 34.96 [34.86–34.99] | 34.88 [34.82–34.89] |
| Resident MiB | 64.05 [63.89–64.09] | 62.77 [62.69–62.83] |
| Handles / threads | 220 [219–221] / 7 | 220 [219–221] / 7 |
| Shutdown ms | 548 [537–567] | 557 [527–586] |

The read reduction is repeatable. CPU time is quantized in roughly 15.6 ms increments. These intervals include one scheduled check and cannot be extrapolated to continuous CPU savings.

## Verification and remaining work

Agent A passed 26 targeted tests and 12 more with the refresh guard. Agent B passed 37 differential and lifecycle cases after correcting its fixture. Raw controls, rejected runs and focused commands are in `a/REPORT.md` and `b/REPORT.md`. The two integration commits are `949149de` and `cb7293e8`. Only the latter contains the refresh change.

All 20 `task gate` stages passed on `cb7293e8` under the existing golden policy. The backend had 994 passes and two Linux-only AppImage skips on Windows. Flutter analysis found no issues. The raw suite reported 1,526 passes, one documentation screenshot skip and three known failures (`media_detail_view`, `09_settings_import`, `10_media_detail_view`). All 12 comparison PNGs matched the Phase 5.3 hashes. No goldens were regenerated. The gate included 12 architecture guards, both formatters, OpenAPI and localization freshness, coverage and 53 Python tests. See `i/baseline-625b6d50` and `i/golden-comparison.json`.

The final Windows and Linux x64 NativeAOT publications retained the existing Serilog IL2104 and FluentValidation IL3053 warnings. On Ubuntu under WSL2, eight authenticated streams each delivered the offline import completion. After expiry the registry was empty, file descriptors went 19 → 27 → 19, SQLite files stayed at five and the process exited with status zero. Flutter Linux Release built on the identical client tree and 81 targeted tests passed. Native Linux desktop behavior remains unverified.

BuildMgr serialized the builds, tests and measurements. Admission is outside all application intervals. The Windows Flutter Release build waited approximately 1,784 s including launch and ran for 254 s. Final paired server publication waited 105 s including launch and ran for 566 s (278 Windows, 288 WSL including its probe). `i/schedule.jsonl` separates submission-to-start and child execution for the scripted batches. The scheduled refresh experiment waited 34 s and ran for 533 s. The gate waited 62.1 s including launch, with 1362.3 s of child execution and 1,362.48 s managed including the wrapper. Pure queue and resource-admission durations (queueSeconds and admissionSeconds) were unavailable separately in the recorded BuildMgr output. Host policy adapted to system load. WSL guest CPU cannot be inferred from its Windows launcher.

**Roadmap.** Keep channel waits, synchronization, notifications, watcher debounce, recovery, offline support, image budgets and memory policy intact. Investigate the pre-existing director lookup separately. A hidden 10k client requested 68 media pages around import completion and 51 around cancellation. Establish which invalidations are necessary for progressive content and search consistency before considering coalescing. A physical desktop is needed for tray click and display timing. No extended soak was performed.
