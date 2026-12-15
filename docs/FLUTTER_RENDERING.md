# Phase 5.3 · Flutter rendering and artwork

In the measured idle interval the Windows client stopped requesting frames after a background job settled, built fewer cards during scroll and retained unrelated covers through detail refresh. Scroll raster time still exceeded the 144 Hz budget. Physical presentation remains unverified.

## Changes and controls

| Commit | Cause and correction | Regression evidence |
|---|---|---|
| `c207b4b7` | Activity kept a repeating controller after hiding its icon. Start and stop at active boundaries. Header watches activity presence, the button watches counts and the open panel still observes full progress. | Three progress updates replaced the title and icon three times each before and zero times after. One outstanding ticker became zero after success, cancellation and failure. |
| `abfdfeca` | Sliver layout reconstructed all cards at every offset. Each mounted tile reuses its widget while the model and builder are identical. Parent updates replace the builder. Leaving the window releases the tile after any transition. | Three one-pixel offsets in the same 1k window called the card factory 54 → 0 times. Jumping away and back rebuilt the cards. Replacing the parent refreshed callbacks. |
| `f94fc947` | Two detail refresh paths cleared the entire decoded cache. The client now evicts the affected cover and creator URLs, including originals and resized keys for the current credentials. A terminal event after reconnect also refreshes a mounted poster. | Returning to 16 thumbnails requested 16 → 1 files, 96,992 → 6,062 bytes. Identical results in all three trials of both current-job and syncing fallback paths. Only the target missed. |

The image probe used distinct loopback URLs serving a textured 360 × 540 WebP. The retained 15 entries represent 11.12 MiB of decoded pixels available for reuse. Separate ports let old entries survive between trials, so compare revisit traffic within each set. The client records only numeric width and retry/reload combinations. Above 64 combinations a detail refresh falls back to the former clear until no live entries remain. Full session invalidation remains in place. No cache limit, source, decode quality or storage format changed.

## Matched Windows runs

Base [5.2](PAGINATION_MEMORY_STARTUP.md) at `d1ac2558`, integrated client at `44adc6b8`. Flutter 3.50.1 on Windows 11, Ryzen 5 2600, 16 GiB, GTX 1660 SUPER, 1920 × 1080 at 144 Hz. BuildMgr serialized jobs with the default policy. The paired measurements ran at a 60% ceiling. The gate was admitted at 35%. Three fresh launches per variant after warm-up, alternating order. Tables show median [range]. Frame columns summarize per-launch medians. A single number for a repeated count means all three agreed. No tail estimates.

A private desktop ran a Profile host with the production Header, Home, grid and detail widgets and a synthetic jobs controller. The probe switched categories, queried the local index for 30 matches, opened details during progress and returned after completion. The index and visible search used separate calls. The fixtures have 700 logical cards and 1,000 members per thousand titles, unique local URLs and six seeded photographic and textured WebP pairs at 360 × 540 and 1200 × 1800. These are new deterministic replays. Historical server-backed timings use different data.

| Profile observation | 1k before → after | 10k before → after |
|---|---|---|
| Card factory calls during scroll | 772 [748–1,024] → 20 | 840 [776–976] → 20 |
| Of which franchise cards | 117 [112–154] → 3 | 126 [117–148] → 3 |
| Flutter build phase, ms | 2.35 [2.34–2.72] → 0.58 [0.50–0.61] | 2.59 [2.23–2.64] → 0.47 [0.40–0.56] |
| VM layout event, ms | 2.33 [2.16–2.56] → 0.15 [0.14–0.15] | 2.61 [2.20–2.66] → 0.14 [0.13–0.15] |
| Raster phase, ms | 13.94 [11.21–14.21] → 17.21 [14.57–22.50] | 12.90 [11.34–13.14] → 14.07 [12.60–17.52] |
| Total span, ms | 25.70 [19.56–25.94] → 35.75 [27.87–44.59] | 22.85 [20.33–23.58] → 26.04 [23.50–35.01] |
| Frames with either stage over 6.94 ms | 89% [86–100] → 100% [99–100] | 85% [82–94] → 100% [83–100] |
| Frames drawn in the post-job idle interval | 222 [143–263] → 0 | 250 [177–259] → 0 |
| First nonempty grid raster finish since runApp, ms | 1,870 [1,847–2,577] → 2,630 [2,115–3,674] | 2,006 [1,709–2,078] → 2,262 [2,029–2,348] |

Both arms reached offsets 1,350 and 0. Layout events include sliver builder work and overlap Flutter build time. Paint event medians at 10k were 105 [102–109] → 92 [91–95] µs. The scroll interval includes settling and diagnostic callbacks. Frame counts varied. At 10k, UI overruns fell from 3 [1–5] to 0 while raster overruns were 97 [90–102] → 95 [65–98]. Engine timestamps do not identify physically missed refreshes. The private desktop and competing host activity make the pacing and first-paint comparison inconclusive. Other CPU use during 1k scrolling was 27–56% before and 65–74% after. The higher observed raster and total times warrant follow-up on an isolated display. No reliable UI/raster thread CPU split or GPU wait trace was available.

Grid images decoded at 360 × 540 for sampled display boxes around 302 × 454. Scroll added 12 loader calls in both versions. Returning to Home changed eight loader misses into eight hits and avoided 240,702 image bytes in every measured Profile launch. The decoded cache at the end grew from 6.67 to 17.06 MiB. This is intentional retention within the existing budget. At 10k the VM counted 28 [24–29] → 23 [23–25] GC notifications. External memory samples excluded much of the decoded storage. Decode duration alone was unavailable. Profile end private commit at 1k rose from 340 [335–361] to 533 [486–544] MiB under unequal load. At 10k it was 450 [408–556] → 421 [406–512] MiB. This short experiment cannot establish the cause of the 1k difference or long-term stability.

### Published Release

A separate 10k workflow loaded Home and received four job events over SSE. Each measured process completed three 34-page passes including job refreshes, 1,650,846 compressed media bytes and 25 cover responses totaling 809,108 bytes. It did not open details. No requests occurred during the sampled idle interval of 2.14–2.24 s. CPU is cumulative across threads. Zero indicates the process counter's resolution.

| Release metric | Before | After |
|---|---|---|
| Post-job idle CPU, ms | 2,422 [2,109–2,578] | 0 [0–31] |
| Process CPU through idle, ms | 11,609 [11,172–12,063] | 8,250 [6,984–8,766] |
| Peak private commit, MiB | 408.7 [407.7–409.4] | 407.7 [404.0–408.8] |
| Peak working set, MiB | 266.9 [266.1–268.8] | 267.2 [264.5–267.5] |
| End private commit, MiB | 381.1 [381.0–397.9] | 374.8 [373.8–375.5] |
| WDDM dedicated memory at idle, MiB | 141.6 [141.5–142.3] | 141.9 [141.9–142.2] |
| First cover demand, ms | 2,561 [2,499–2,712] | 2,910 [2,473–3,300] |

Peak memory and first demand ranges overlap. The strongest process evidence is the reduction in post-job CPU. The first excluded Release warm-up on the base requested 75 covers and peaked at 707 MiB. No measured run repeated that behavior. The data establish no startup or GPU improvement.

## Verification and roadmap

`task gate` passed on `44adc6b8` with both formatters, OpenAPI and localization freshness, full Flutter analysis, coverage, 12 architecture guards and 53 Python tests. The backend had 987 passes and two Linux-only AppImage skips on Windows. The raw Flutter run had 1,522 passes, one skip and three known differences in `media_detail_view`, `09_settings_import` and `10_media_detail_view`. All 12 comparison images matched the 5.2 hashes. The existing golden policy accepted them. No reference changes were made.

Agent A passed 59 focused tests and Agent B passed 116. Linux x64 Release built under WSL2 and 79 focused tests passed there. The systemd user-session warning did not prevent the build. There was no native Linux GPU test. The server tree is unchanged from `45e14acd`, so the published Windows and Linux NativeAOT evidence from [5.2](PAGINATION_MEMORY_STARTUP.md) still applies. No backend republish was needed.

The first widget pilots stopped before measurement because one fade was still active and one mock detail read had not completed. Corrected barriers reproduced both problems on the original code. All measured process launches completed. Host interference limits timing interpretation. The two BuildMgr queue waits for initial Windows builds were 319 and 676 seconds. The gate waited 1,168 seconds behind other work and ran for 1,761 seconds. These waits and compilation are excluded. The initial Python launcher exposed only its shim to BuildMgr counters. The paired batch used the explicit interpreter.

Keep the existing lazy grid, thumbnail quality, retry policy and image budgets. No evidence justified further painting boundaries, image concurrency controls, custom caches or changes to the index. Prioritize a real display trace of image-heavy scrolling and detail return, including the 1k memory difference and the cost of the three refresh passes. Keep deep pagination and dense imports as independent follow-ups. See [replay instructions](TESTS_AND_AUDIT_GUIDE.md#phase-53-replay) and the external reports, scripts and raw runs at `H:/Projects/tsu53-d1ac-01`.
