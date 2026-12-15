# Phase 5.2 performance review

The three changes cover logical pagination, the lifetime of decoded Flutter responses and the server's one-time startup callback. They preserve the offset API, media and statistics definitions, persistent schema, retry offsets, session invalidation and image-cache settings. The [Phase 5.1 report](LARGE_LIBRARY_PERFORMANCE.md) remains the historical comparison.

The [Phase 5.3 follow-up](FLUTTER_RENDERING.md) records engine timing, scroll work, post-job idle CPU and image cache behavior.

## Published builds and protocol

| Implementation | Git revision |
|---|---|
| 5.0 | `e64221257a01c6e55ce3eccc03f1c62b3ae0ea03` |
| 5.1 | `f5811a20b96c4f080731531b3cbcfb928355eeea` |
| 5.2 | `45e14acd24abec8b0f0b591ba8b1148341fc8743` |
| 5.2 Windows client | `705116de5a3ee7893863492e595d0b5944daff3d` with the same Flutter tree as the integrated server revision |

Windows 11 Pro build 26300, Ryzen 5 2600 (6 cores, 12 threads), 16 GiB RAM, GTX 1660 Super, 1920 × 1080 at 144 Hz, Balanced power plan. The native Windows fixtures and Release bundles used SSD storage. Evidence was on a separate SATA hard drive. Linux results use Ubuntu 24.04 under WSL2, kernel 6.18.58.1, four logical processors and about 3.8 GiB. Both servers use .NET SDK 10.0.405, Release NativeAOT x64 and the published SQLite library. Flutter 3.50.1, Dart 3.14.0. BuildMgr serialized builds and workloads. Its waits and build times are excluded.

The Phase 5.0 generator populated a fresh empty schema. Each block of five records cycles through books, manga, anime, TV and movies. Four members per ten titles form a confirmed franchise. That yields 700 logical cards per 1,000 records. IDs, multilingual titles, aliases, progress, history, linked sources, review flags, notes and 256 synthetic cover patterns are deterministic. At 100k there are 80k seasons, 100k events and 10k franchises. All implementations started from copies with matching closed database hashes at each size. Mutations used independent 1k copies. The offline preview creates no media. No system cache flushes or live libraries were used.

Durations in milliseconds and memory in MiB show medians and ranges. Small samples do not support tail percentiles. The Windows process counters distinguish private commit, resident working set and cumulative CPU. Linux private resident pages and process read counters have different meanings. Observer and socket overhead is included in loopback latency. SQL replay, managed handler allocations, Profile heap observations and published process resources each have their own controls.

## Published NativeAOT pagination

Fresh server processes on warm files, one excluded warm-up per arm. The requests use 50 logical cards and default creation order. The first request comes after the startup timer for measured runs. Next are a repeat, offset 50, a first visit to offset N/2, a repeat there, another 50 forward and an unaligned jump. Versions rotate within a round. A first-page hit only compares with another first-page hit.

| Platform, titles, version | n | First | Hit | Second | Deep | Deep hit | Deep +50 |
|---|---|---|---|---|---|---|---|
| Windows 10k 5.0 | 7 | 395 [364–483] | 1.17 [0.95–1.67] | 1.04 [0.82–1.42] | 1.16 [1.11–1.93] | 1.1 [0.89–1.47] | 1.33 [0.84–1.62] |
| Windows 10k 5.1 | 7 | 93.5 [86.1–141] | 1.2 [0.93–1.61] | 70.7 [65.8–88.0] | 71.7 [66.4–94.4] | 1.32 [1.03–1.72] | 70.5 [63.2–102] |
| Windows 10k 5.2 | 7 | 97.6 [79.4–123] | 1.3 [1.14–1.56] | 3.9 [3.78–7.08] | 70.0 [58.4–79.7] | 1.19 [0.88–1.58] | 4.28 [3.61–6.94] |
| Linux 10k 5.1 | 6 | 80.5 [70.6–88.4] | 1.47 [1.19–1.86] | 56.0 [55.4–78.2] | 64.6 [54.1–120] | 1.76 [1.52–2.12] | 58.8 [49.0–71.7] |
| Linux 10k 5.2 | 6 | 77.4 [63.7–108] | 1.57 [1.2–1.93] | 5.65 [3.83–14.0] | 64.8 [45.3–86.1] | 1.52 [1.16–2.29] | 4.93 [4.36–5.9] |
| Windows 100k 5.0 | 3 | 4797 [4234–5372] | 1.3 [1.14–1.48] | 1.28 [1.18–1.7] | 1.45 [1.41–1.57] | 1.15 [1.06–1.46] | 1.34 [1.06–1.54] |
| Windows 100k 5.1 | 2 | 890 [829–951] | 1.56 [1.47–1.65] | 850 [728–972] | 1250 [1225–1275] | 1.22 [1.21–1.22] | 1326 [1250–1402] |
| Windows 100k 5.2 | 2 | 801 [688–915] | 1.25 [1.1–1.4] | 3.99 [3.77–4.2] | 771 [711–832] | 1.14 [0.96–1.31] | 5.7 [4.47–6.94] |

The two-request sums below precede the median calculation. The longer workflow also includes the two hits and unaligned jump. At 10k the random metric averages five seeded offsets per trial. The index sweep covers all 7,000 logical cards in 14 requests, each with a separate search-field response key. Invalidation changes cover-blur preferences and verifies that the page changes and then returns to its former content after restoration.

| Platform, titles, version | n | First + second | First + deep | Seven requests | Process CPU ms | Private at end¹ |
|---|---|---|---|---|---|---|
| Windows 10k 5.0 | 7 | 396 [365–483] | 396 [366–484] | 402 [371–490] | 391 [344–453] | 98.6 [98.5–98.7] |
| Windows 10k 5.1 | 7 | 161 [156–218] | 165 [154–220] | 376 [369–507] | 375 [328–469] | 52.6 [49.5–52.7] |
| Windows 10k 5.2 | 7 | 101 [83.3–128] | 164 [138–203] | 178 [151–221] | 172 [141–188] | 42.6 [42.5–42.8] |
| Linux 10k 5.1 | 6 | 140 [127–159] | 147 [129–201] | 319 [285–398] | 360 [320–450] | 92.7 [91.5–93.9] |
| Linux 10k 5.2 | 6 | 82.7 [68.8–122] | 144 [109–194] | 163 [126–224] | 180 [140–230] | 82.5 [82.0–83.1] |
| Windows 100k 5.0 | 3 | 4798 [4235–5373] | 4799 [4235–5373] | 4804 [4243–5381] | 4625 [4016–5000] | 662 [662–663] |
| Windows 100k 5.1 | 2 | 1740 [1557–1923] | 2140 [2054–2227] | 5848 [5438–6258] | 5398 [5328–5469] | 41.8 [41.8–41.9] |
| Windows 100k 5.2 | 2 | 805 [691–919] | 1573 [1399–1747] | 1590 [1414–1766] | 1539 [1406–1672] | 53.7 [53.3–54.0] |

¹ Windows private commit and Linux private resident MiB. CPU covers the server between the pre-request and final workflow samples. The complete search-field pass below is a separate interval.

| Platform, titles, version | n | Random | Books by title | Status by score | Source | Search | Invalidated | Sweep |
|---|---|---|---|---|---|---|---|---|
| Windows 10k 5.0 | 7 | 1.16 [1.09–1.34] | 1.23 [0.96–1.4] | 1.05 [0.97–1.68] | 1.2 [1.14–1.9] | 1.24 [1.03–1.34] | 372 [304–470] | 581 [499–755] |
| Windows 10k 5.1 | 7 | 68.8 [63.7–88.9] | 41.4 [34.4–47.7] | 27.7 [26.2–38.9] | 109 [93.7–126] | 105 [94.2–119] | 70.7 [62.9–93.1] | 624 [541–690] |
| Windows 10k 5.2 | 7 | 69.5 [57.3–74.7] | 9.37 [7.26–11.4] | 4.62 [3.57–5.19] | 5.51 [4.81–6.41] | 9.17 [7.77–15.3] | 72.4 [60.9–89.9] | 618 [490–631] |
| Linux 10k 5.1 | 6 | 60.0 [48.7–77.9] | 29.3 [22.8–43.4] | 21.2 [19.6–24.1] | 84.7 [71.9–115] | 91.4 [76.1–101] | 57.8 [48.7–61.3] | 684 [537–1025] |
| Linux 10k 5.2 | 6 | 57.2 [48.5–63.3] | 9.18 [8.22–15.0] | 3.84 [3.21–4.95] | 5.37 [5.01–8.99] | 8.9 [8.13–11.1] | 58.1 [45.5–66.3] | 554 [502–684] |

At 100k the same process then served grouped TV, basic statistics and two offline Goodreads previews of one synthetic book. The preview column uses the second preview. The private peak is the highest checkpoint sample for this sequence. The historical 188-request sweep observed 2,183 and 631 MiB in 5.0 and 5.1. Its different workload precludes a direct comparison with these peaks.

| Platform, titles, version | n | Grouped TV | Basic stats | Preview | Sampled private peak | Peak working set | CPU ms |
|---|---|---|---|---|---|---|---|
| Windows 100k 5.0 | 3 | 7335 [6338–8404] | 4883 [3841–5130] | 10683 [10354–11188] | 1475 [1208–1491] | 1518 [1513–1585] | 35219 [32500–37469] |
| Windows 100k 5.1 | 2 | 811 [801–822] | 1066 [1056–1076] | 2158 [1998–2318] | 301 [290–311] | 300 [292–308] | 11148 [11047–11250] |
| Windows 100k 5.2 | 2 | 751 [691–810] | 1016 [961–1071] | 1850 [1790–1910] | 267 [263–272] | 299 [295–303] | 6984 [6328–7641] |

The 100k HTTP series is short and descriptive. Two rounds have complete three-way results. A third old-server observation survives independently. The 100k warm-up launches took over five seconds to reach readiness and did not provide comparable timer conditions. They are excluded. The extra order selection on a first distant jump still costs hundreds of milliseconds compared with slicing the old fully materialized library. Nearby offsets reuse the order and exact count. The first-page and memory gains over 5.0 remain substantial. The 10k complete traversal is still expensive. No improvement is claimed for a response-cache hit, a full sweep, statistics or the unchanged import path.

## Why page selection changed

A cold ordered page still requires the logical candidate set, including entire eligible franchises. The versioned response cache already handled exact repeats. A new offset could repeat the full order and count even when the previous page had just established both. The grouped reader retains one 800-key window for 50-card browsing and one 8,000-key window for 500-card search-field passes. New orders replace old ones in those slots. Unaligned requests crossing a boundary get a complete window starting at the requested offset. Only the requested cards and their members and seasons are hydrated. Existing version checks, missing-key recovery, deferred read transactions and ten-minute expiry still apply.

For deep creation-date pages the full-frame ordered count lets SQLite sort before counting while keeping ties and exact totals. ID lists use one JSON parameter per list with SQLite's `json_each`. No new DB objects or persisted caches were added. On an order miss the ordinary candidate scan, confirmed-franchise lookups and temporary sort remain. A diagnostic replay of one 10k media statement took 8.42 [6.99–10.62] versus 5.72 [5.27–7.70] ms with 221,088 versus 162,720 allocated bytes. Binding alone was more expensive. Removing ordering would jeopardize deterministic hydration.

### Release JIT handler diagnostics

Seven matched 10k pairs isolate handler work from HTTP. The cold 50-card page cost a paired median 6.73 ms more. Page two fell from 62.09 to 2.65 ms. Both pages together fell from 116.11 to 64.26 ms, faster in every pair. A deep page fell from 62.83 to 54.95 ms. First plus deep was inconclusive. The broader browse sequence fell from 365 to 186 ms.

The historical 10k search-field sweep took 377 ms in 5.0 and 566 ms in 5.1. The fresh matched 5.1 and 5.2 tests took 471 [460–483] and 455 [431–492] ms, with a paired difference of −14.84 [−41.47 to +31.85] ms. Both executed 99 statements including transaction control. The older 11-statement implementation kept the entire hydrated result. The bounded versions load only requested pages. Managed allocation for 14 pages fell from 71.43 to 69.69 MiB. Timing and CPU improvements for the complete sweep remain unproven.

At 100k, eight browse requests including invalidation issued three ordered key reads instead of six. Both hydrated 417 media rows. Managed allocation fell from 174.12 to 88.26 MiB. A cold read emitted more narrow keys, from 161 to 911 total reader rows including counters and hydrated rows. First-page allocation moved from 28.96 to 29.05 MiB. Keeping all page entities, independently caching totals and adding new persistent indexes were unnecessary for this change.

## Published Windows client

Each series ran one warm-up and fresh Release processes on a private Windows desktop, with an isolated profile, local server and loopback observer. Launches are paired by workload and ordinal in per-version blocks. Absolute timings can drift between blocks. Proxy timestamps identify the first request for a cover and the end of the last media response. They do not prove first paint or index publication. An owned-window gradient probe during warm-up could not establish reliable presentation timing. The driver attempted scroll and detail interactions and sampled five idle seconds. No successful detail fetch was established in this driver. Profile diagnostics cover actual navigation.

| Platform, titles, version | n | First cover | Last page | Peak private | Peak working set | Final private | Process CPU ms |
|---|---|---|---|---|---|---|---|
| Windows 1k 5.1 | 3 | 1919 [1797–1943] | 1358 [1232–1438] | 370 [368–376] | 234 [233–241] | 353 [350–357] | 5500 [5328–5562] |
| Windows 1k 5.2 | 3 | 1746 [1654–1790] | 1381 [1340–1468] | 359 [358–361] | 223 [223–224] | 342 [341–343] | 5391 [4844–5438] |
| Windows 10k 5.0 | 7 | 6752 [6293–7999] | 7715 [7162–9001] | 389 [387–391] | 259 [256–262] | 374 [366–381] | 19297 [18219–20094] |
| Windows 10k 5.1 | 7 | 1693 [1546–1811] | 3075 [2766–3590] | 522 [521–525] | 363 [361–367] | 511 [498–515] | 7641 [7297–8625] |
| Windows 10k 5.2 | 7 | 1762 [1624–2271] | 3029 [2848–3538] | 415 [392–422] | 260 [251–264] | 402 [377–409] | 7547 [6406–8859] |
| Windows 25k 5.1 | 2 | 1703 [1690–1716] | 6467 [6248–6686] | 757 [744–770] | 576 [570–582] | 732 [725–738] | 16836 [15828–17844] |
| Windows 25k 5.2 | 2 | 1811 [1809–1812] | 6172 [6109–6234] | 506 [502–510] | 320 [317–323] | 481 [478–485] | 15078 [14922–15234] |

At 10k all versions transferred 2,416,932 bytes in 34 media requests. The earlier 5.1 comparison found 375 → 504 MiB peak private commit and 6,041 → 1,834 ms first cover demand. This replay reproduces the increase and recovers about 107 MiB of the 133 MiB gap. First cover demand and last response ranges overlap between 5.1 and 5.2. Cover counts varied, with 25 in 5.0 and medians of 42 in 5.1 and 5.2. Synthetic gradients limit extrapolation to photographs. The results support an ownership fix and continued progressive availability. The smaller Release series retain three valid launches per arm at 1k and two at 25k. Treat these as supporting observations. They establish no GPU or frame pacing improvement.

## Flutter memory ownership

A shared Dio cancellation token kept completed interceptor futures reachable through the active Riverpod library pass. Retaining paths showed the response, interceptor state, futures and listeners leading back to the token. The pass now owns the in-flight page's token only and clears it on every completion or failure. A refresh during a preview cannot start another page from the previous pass. No other state, loading, image, layout or rendering policy changed.

Seven matched Windows Profile pairs per size used identical page replays. The following values are diagnostic medians.

| Titles | Peak private 5.1 → 5.2 | Settled Dart heap | Retained decoded page lists |
|---|---|---|---|
| 1k | 356.8 → 356.8 | 38.7 → 31.6 | 4 → 1 |
| 10k | 492.2 → 393.5 | 153.2 → 52.3 | 34 → 0 |
| 25k | 738.8 → 473.9 | 353.2 → 101.1 | 85 → 0 |

At 10k both clients retained 17,000 media models after the extended workload. Model construction, prefix publication and image demand were controlled. Both made 34 requests, fetched 15 covers and held 7.7 MiB in the image cache in the matched replay. Median external memory was 14.9 MiB in each arm. Repeating with previews disabled, only one preview or no cover downloads still retained all 34 old lists. A separate set of seven 10k pairs reproduced the heap reduction. Profile GC frequency was 12.2 versus 14.0 events/s, model creation 7,232 versus 6,574/s and client CPU 7.9 versus 7.4 s. High host utilization and overlapping ranges preclude a timing claim. Model throughput is a partial allocation measure. Total Dart and native allocation rates were unavailable.

Nine passes per size exercised categories, Home and detail navigation, an active job, profile changes and retry after a 503. The final state retained one pass of models, one Home, and zero detail states in both versions. Remaining index counts varied with natural collections. This is evidence for bounded current-pass retention over the observed interval. It cannot establish long-term memory stability or attribute all process memory to Dart.

## Startup experiment

The old three-second callback evicted the application cache, cleared SQLite pools, ran two aggressive managed collections around finalization and requested a Windows working-set trim or Linux allocator trim. A disposable Windows NativeAOT export at the 5.1 revision varied those actions while keeping executable layout fixed. The native startup configuration, five-minute idle service, window-close behavior and manual trim remain unchanged.

Seven trials per arm followed warm-up. Of 152 launches, 26 were warm-ups and 14 were invalid attempts, leaving 112 accepted observations across the warm, initially idle and 100k scenarios. Six response classes agreed. On the 10k warm workload the stock post-timer request took 88.76 [74.45–126.00] ms versus 1.90 [1.67–2.84] with managed collection alone. Faults fell from 4,726 to 16. The median whole-navigation change varied from −106 to +28 ms across pairs. With an initially idle 10k library the first grouped request took 93.11 versus 77.63 ms. End private commit was 40.06 versus 39.61 MiB.

Removing only the Windows working-set operation left the 10k repeat at 80.3 ms. Omitting managed collection alone left it at 101.2 ms. Keeping pool clearing and collection while preserving the cache and resident pages yielded 2.06 ms. Disabling everything yielded 1.90 ms but left 50.6 MiB private at 10k and 62.4 MiB at 100k, versus 42.0 and 51.2 with managed collection alone. This supports retaining the existing one-time managed collection. No experimental switch ships.

At 100k the stock and managed-only arms measured 594 versus 1.45 ms on the first repeated request, 12,783 versus seven faults and 130,992 versus zero KiB of process reads. These counters include soft faults and cached reads. Whole navigation including observer work fell from 2,081 to 1,491 ms and CPU from 2,672 to 2,094 ms. All seven pairs improved on navigation. End private commit was 50.9 versus 51.2 MiB and working set 44.6 versus 84.7 MiB. Retaining resident pages costs physical memory. The paired median for statistics was 32 ms higher and shutdown 10.2 ms higher. All seven shutdown differences were positive.

### Integrated startup check

Fresh processes ran a first grouped request after readiness, two repeats before the timer, a return around T+3.55 seconds, page two and statistics. These measurements include both accepted backend changes. The controlled Windows experiment above separates the timer effect. Linux uses its own control.

| Platform, titles, version | n | Ready | First | Before timer | After timer | Return faults | Shutdown |
|---|---|---|---|---|---|---|---|
| Windows 10k 5.0 | 7 | 208 [174–446] | 406 [361–1050] | 1.56 [1.1–2.05] | 393 [351–469] | 19603 [19541–19709] | 554 [547–571] |
| Windows 10k 5.1 | 7 | 189 [158–642] | 75.7 [68.4–144] | 1.57 [1.04–2.34] | 77.6 [1.31–107] | 4600 [4–4633] | 548 [533–561] |
| Windows 10k 5.2 | 7 | 186 [161–357] | 98.5 [76.4–249] | 1.03 [0.95–1.64] | 1.12 [0.9–2.02] | 5 [2–5] | 546 [537–622] |
| Linux 10k 5.1 | 7 | 172 [156–240] | 61.7 [58.6–80.4] | 1.73 [1.18–1.98] | 52.8 [45.4–66.6] | 2201 [2189–2244] | 541 [522–549] |
| Linux 10k 5.2 | 7 | 180 [156–197] | 63.2 [59.4–84.2] | 1.33 [1.1–2.29] | 1.19 [0.96–2.52] | 0 [0–11] | 632 [622–647] |

The integrated Linux shutdown median rose from 541 to 632 ms in this timer sequence. Treat this as a regression to investigate. The seven paired return and next-page requests together still saved about the same amount of time. Shutdown runs after user interaction. The Linux experiment combines pagination and startup changes and cannot attribute that cost to either change alone. One Windows 5.1 launch took 642 ms to become ready. Its scheduled return at T+3.55 seconds preceded the timer, explaining the 1.31 ms minimum. The table keeps that launch as part of the fixed-time workflow. Use the independent timer controls for attribution.

## Verification and roadmap

Of 1,180 paired published operations including warm-ups, none differed in the checked fields. These include status, counts and response hashes except for preview, which checks status, byte length and cardinality. The published Windows responses matched all 198 Phase 5.1 oracle cases. The extension exercised 196 slices and eight reads raced against status writes. It checked the before and after results and subsequent invalidation. The tests cover ties, offset boundaries, out-of-range counts, sort directions, aliases, sources, category and status qualification, member summaries, counting modes and promoted categories. No contract or schema migration was needed.

On the integrated code, `task gate` passed. Windows deterministic backend tests passed 987 with two Linux-only skips. Both AppImage tests passed separately on Linux. Flutter analysis, 12 architecture guards, formatting, OpenAPI and localization freshness, coverage checks and 53 engineering tests passed. NuGet and Pub advisory checks and secret scanning passed. Dependency drift is informational.

Strict goldens remain red. The raw full suite had 1,514 passes, one skipped documentation screenshot and three failures. The separate strict subset had 23 passes and three failures. All 12 comparison images for `media_detail_view`, `09_settings_import` and `10_media_detail_view` matched the Phase 5.1 files byte for byte. The repository policy accepted the known Phase 3.3 pairs. No reference images changed.

1. Measure filter churn, first-page-only sessions, distant jumps and unusually large franchises before tuning key lookahead. Investigate remaining hydration and member queries independently of full-order selection.
2. Keep checking exact totals, snapshot behavior, per-page cancellation and memory after navigation. Obtain presentation timestamps on a controlled display and longer idle and active traces before setting frame or memory budgets.
3. Watch first statistics, shutdown, startup collection pauses under concurrent work and Linux allocator behavior. Keep the existing idle, manual and recovery paths covered. Continue the earlier roadmap for dense imports and advanced statistics as separate investigations.

## Evidence and exclusions

The retained evidence root is `H:/Projects/tsu52-f581-01`. Use `REPORT.md` and the three agent reports under `a`, `b` and `c` for ownership, plans, CPU, GC, retention paths, trials and experiment controls. The coordinator's `native.csv`, `ui.csv`, distribution files, `api-pairs.csv` and raw JSONL preserve request sequences, response size, hashes, invalidations, host load and exclusions. See the [verification guide](TESTS_AND_AUDIT_GUIDE.md#phase-52-replay) for replay.

Initial BuildMgr queue expiries, SDK and WSL path corrections, a Python module-name collision, admission stops and partial series are outside reported timing. Repeated launches that exceeded 55% Windows host utilization were excluded from coordinator comparisons. The first two 10k candidate UI batches contributed no timed launches. A 65-second observer timeout on a previously closed client's event stream was attributed by launch timestamp and retained separately. The higher-load legacy sweeps are retained for request checks only. The first Linux pagination pair was repeated under observation. Both attempts experienced host interference and remain outside the six-pair comparison. WSL guest utilization does not fully capture Windows interference. The Windows timer batch resumed under a 35% BuildMgr CPU ceiling after the first few runs at 60%. Interpret small differences cautiously. Agent-specific exclusions and all warm-ups remain in the evidence directory. Timing comparisons with substantial overlap are inconclusive.
