# Phase 5.1 large-library performance

See [Phase 5.2 measurements](PAGINATION_MEMORY_STARTUP.md) for the follow-up on grouped paging, Flutter response retention and the startup timer. The 5.1 findings and roadmap below record the earlier state.

Measured on 14 December 2026 against `e64221257a01c6e55ce3eccc03f1c62b3ae0ea03`. The integrated implementation is `bceb9962e38d1b4aae76aa5e70d34719f844a1d9`. The comparison targets initial useful content, exact card order, statistics, preview and successful completion of offline jobs. It retains the existing HTTP, schema, queue, authentication, offline and profile contracts.

## Main findings

At 100k the grouped miss median fell from 3,869 to 650 ms, grouped TV from 5,542 to 637 ms, basic statistics from 3,675 to 830 ms and the single-book preview from 6,458 to 1,528 ms. At 25k the median request-to-completion time for four offline books and one subscriber fell from 9.98 to 2.42 seconds. At 10k the warm Windows client's median first cover request moved from 6.04 to 1.83 seconds with the same 34 media requests.

Two costs need follow-up. At 100k a first deep grouped page after a cached first page took 1,146 ms compared with 1.08 ms for a slice of the old fully materialized library. On the 10k Windows client, median peak private commit increased by about 129 MiB. The transfer and memory observations include a progressive grid and subsequent navigation. There is no frame-time or leak conclusion.

## Reference point

The Phase 5.0 Windows run measured 4,573 ms for a grouped miss at 100k, 1.02 ms for a hit, 7,494 ms for grouped TV, 4,816 ms for basic statistics and 6,655 ms for a one-book preview. At 25k the final interval after 100% measured 6,277 ms. A 10k Home load used 34 pages and 2.30 MiB. The comparisons below use a fresh base run on the same host to account for load variation. The old 100% event preceded finalization. Use request-to-Completed as the common job endpoint.

See [the mechanisms and tradeoffs](#why-the-work-changed), [reproduction protocol](#reproducing-the-comparison) and [verification and roadmap](#verification-and-roadmap). A dash indicates a scenario outside the measured matrix.

## Published Release measurements

Each pair runs from base to candidate. Durations are milliseconds. Use each operating system as its own control. The first, higher-load 100k series in each arm is excluded from paired timing and retained in the raw files. First, repeated and fresh-key requests are distinct. All warm-up samples remain available.

### Windows

| Rows | Grouped miss | Grouped hit | TV miss | Basic stats |
|---|---|---|---|---|
| 1000 | 26.4 → 7.78 | 1.31 → 0.92 | 47.9 → 6.84 | 28.8 → 4.72 |
| 5000 | 148 → 22.4 | 0.84 → 0.84 | 210 → 15.8 | 169 → 27.3 |
| 10000 | 340 → 75.7 | 1.00 → 1.50 | 537 → 63.5 | 350 → 81.5 |
| 25000 | 894 → 132 | 0.87 → 0.89 | 1,525 → 138 | 1,001 → 183 |
| 50000 | 1,977 → 297 | 0.95 → 0.93 | 3,171 → 287 | 1,922 → 389 |
| 100000 | 3,869 → 650 | 0.93 → 1.10 | 5,542 → 637 | 3,675 → 830 |

| Rows | Flat miss | Deep flat | TV status | Search | Linked source |
|---|---|---|---|---|---|
| 1000 | 4.15 → 2.75 | 6.65 → 5.54 | 3.26 → 3.03 | 15.5 → 7.54 | 8.68 → 3.43 |
| 5000 | 5.30 → 2.91 | 13.0 → 10.2 | 3.38 → 3.03 | 59.7 → 35.2 | 18.0 → 3.15 |
| 10000 | 19.9 → 3.96 | 38.3 → 31.3 | 5.47 → 3.60 | 119 → 53.9 | 53.5 → 5.12 |
| 25000 | 34.0 → 3.36 | 87.6 → 65.4 | 17.0 → 3.82 | 238 → 41.2 | 113 → 3.12 |
| 50000 | 73.0 → 3.34 | 182 → 126 | 26.4 → 3.35 | 352 → 41.4 | 214 → 4.40 |
| 100000 | 144 → 2.86 | 355 → 223 | 66.0 → 3.96 | 952 → 44.8 | 433 → 3.88 |

| Rows | Grouped first | Deep grouped first | Deep grouped hit | Search fields 500 first |
|---|---|---|---|---|
| 1000 | 36.1 → 9.91 | 1.58 → 9.54 | 0.91 → 0.92 | 65.7 → 39.9 |
| 5000 | 349 → 32.0 | 0.90 → 29.0 | 0.85 → 0.90 | 167 → 62.5 |
| 10000 | 343 → 111 | 1.03 → 96.5 | 1.11 → 1.16 | 490 → 113 |
| 25000 | 2,381 → 275 | 0.85 → 325 | 0.87 → 1.05 | 1,083 → 245 |
| 50000 | 4,825 → 353 | 0.89 → 471 | 0.88 → 0.87 | 2,213 → 339 |
| 100000 | 3,650 → 670 | 1.08 → 1,146 | 0.84 → 1.08 | 4,409 → 728 |

The deep grouped page follows the first page of the same filter. Base can slice the previously materialized library. Candidate selects a new page on this request. A flat miss means a distinct page key. A filtered total may already be available to the candidate. A single first observation is descriptive only.

### Linux under WSL2

| Rows | Grouped miss | Grouped hit | TV miss | Basic stats |
|---|---|---|---|---|
| 1000 | 40.1 → 10.9 | 1.15 → 1.41 | 42.4 → 11.6 | 39.8 → 6.97 |
| 10000 | 452 → 44.1 | 1.12 → 1.26 | 588 → 34.2 | 315 → 50.5 |

| Rows | Flat miss | Deep flat | TV status | Search | Linked source |
|---|---|---|---|---|---|
| 1000 | 4.21 → 3.94 | 5.96 → 5.54 | 4.16 → 4.60 | 13.0 → 8.42 | 10.5 → 6.08 |
| 10000 | 10.5 → 3.81 | 25.4 → 20.7 | 4.68 → 3.56 | 75.2 → 38.3 | 36.8 → 4.66 |

| Rows | Grouped first | Deep grouped first | Deep grouped hit | Search fields 500 first |
|---|---|---|---|---|
| 1000 | 36.6 → 9.33 | 1.12 → 11.2 | 1.04 → 1.46 | 40.8 → 52.7 |
| 10000 | 360 → 52.0 | 469 → 52.1 | 1.13 → 1.12 | 380 → 101 |

The deep grouped page follows the first page of the same filter. Base can slice the previously materialized library. Candidate selects a new page on this request. A flat miss means a distinct page key. A filtered total may already be available to the candidate. A single first observation is descriptive only.

### Offline Windows imports

| Rows | Preview 1 | Preview 250 | New 25 | Duplicate 25 |
|---|---|---|---|---|
| 1000 | 58.4 → 22.8 | 64.2 → 26.2 | 125 → 34.4 | 110 → 43.9 |
| 5000 | 326 → 57.9 | 314 → 104 | 599 → 147 | 674 → 128 |
| 10000 | 591 → 137 | 734 → 198 | 1,449 → 398 | 1,520 → 264 |
| 25000 | 1,563 → 317 | 1,907 → 793 | 8,561 → 735 | 8,298 → 635 |
| 50000 | 3,332 → 638 | 4,052 → 1,503 | — → — | — → — |
| 100000 | 6,458 → 1,528 | 8,279 → 3,252 | — → — | — → — |

| Rows | Job creation estimate | First running age | To completed, 1 subscriber | To completed, 4 subscribers | Final stage, 1 subscriber | Cancel to terminal |
|---|---|---|---|---|---|---|
| 1000 | 57.2 → 21.9 | 0.44 → 0.45 | 801 → 713 | 823 → 767 | 66.5 → 18.5 | 1.84 → 1.58 |
| 5000 | 308 → 61.8 | 0.51 → 0.59 | 1,736 → 966 | 1,560 → 1,005 | 407 → 55.9 | 16.7 → 2.18 |
| 10000 | 549 → 123 | 0.46 → 0.54 | 3,104 → 1,381 | 2,966 → 1,364 | 879 → 112 | 2.11 → 3.03 |
| 25000 | 1,510 → 304 | 0.41 → 0.40 | 9,982 → 2,419 | 12,188 → 2,549 | 5,370 → 346 | 2,669 → 2.66 |

Completion spans the commit request through the Completed event. The final stage is observed from the last Running event at 100% on base and the final pre-100% Running event on the candidate. This second metric depends on SSE coalescing. Use the independent stage trace and total completion time to assess actual work. Cancellation arrives at different stages as worker and commit timing changes.

### Linux synthetic writes

| Rows | Single client, 25 titles | Two clients, 50 titles |
|---|---|---|
| 1000 | 172 → 49.9 | 381 → 126 |
| 10000 | 1,738 → 297 | 3,324 → 620 |

### Windows Flutter with 10,000 titles

| Launch-relative event or resource | Base | Candidate |
|---|---|---|
| Visible window | 591 | 532 |
| First card response | 1,230 | 1,084 |
| First cover request | 6,041 | 1,834 |
| Last card response | 1,820 | 1,722 |
| Total upstream card requests, ms | 259 | 259 |
| Last member response | 6,885 | 2,760 |
| Total upstream member requests, ms | 338 | 299 |
| Media requests | 34.0 | 34.0 |
| Body bytes | 2,416,932 | 2,416,932 |
| Peak client commit, MiB | 375 | 504 |
| Peak client working set, MiB | 243 | 363 |

### Server resources

For each full scenario the table reports high-water working set, maximum sampled private commit on Windows or private resident memory under Linux, total process CPU seconds and average host CPU percent. Sampled peaks can miss short spikes. The API sweep retains distinct cache entries. Each process runs one scenario. The UI row measures its server.

| Platform | Work | Rows | Peak RSS MiB | Private MiB | CPU s | Host % |
|---|---|---|---|---|---|---|
| Windows | API | 1000 | 105 → 66.1 | 106 → 66.3 | 0.98 → 0.53 | 48.8 → 26.2 |
| Windows | API | 5000 | 391 → 75.1 | 384 → 75.4 | 3.45 → 1.19 | 32.4 → 27.4 |
| Windows | API | 10000 | 405 → 109 | 403 → 108 | 7.55 → 2.62 | 43.3 → 41.2 |
| Windows | API | 25000 | 840 → 190 | 852 → 201 | 18.2 → 4.89 | 37.0 → 32.8 |
| Windows | API | 50000 | 1,077 → 360 | 1,092 → 369 | 37.7 → 9.02 | 35.2 → 35.9 |
| Windows | API | 100000 | 2,147 → 606 | 2,183 → 631 | 73.2 → 17.7 | 26.6 → 36.4 |
| Windows | Import | 1000 | 224 → 185 | 214 → 191 | 25.1 → 9.16 | 27.7 → 35.1 |
| Windows | Import | 5000 | 501 → 414 | 463 → 367 | 24.2 → 6.48 | 28.0 → 22.2 |
| Windows | Import | 10000 | 744 → 362 | 749 → 360 | 55.1 → 13.8 | 26.2 → 30.9 |
| Windows | Import | 25000 | 1,167 → 431 | 1,164 → 430 | 258 → 35.4 | 39.6 → 31.2 |
| Windows | Import | 50000 | 772 → 339 | 786 → 349 | 37.1 → 10.6 | 29.6 → 27.4 |
| Windows | Import | 100000 | 1,495 → 526 | 1,526 → 539 | 73.9 → 23.1 | 20.6 → 29.6 |
| Windows | UI | 10000 | 192 → 207 | 189 → 203 | 4.31 → 5.08 | 35.2 → 30.4 |
| Linux | API | 1000 | 148 → 115 | 140 → 108 | 1.16 → 0.82 | 27.7 → 26.3 |
| Linux | API | 10000 | 550 → 158 | 538 → 151 | 7.89 → 2.02 | 28.6 → 28.3 |
| Linux | Writers | 1000 | 230 → 161 | 223 → 137 | 4.44 → 1.50 | 31.4 → 29.6 |
| Linux | Writers | 10000 | 768 → 475 | 753 → 452 | 41.6 → 7.61 | 40.5 → 35.7 |

### Distribution detail

Each cell gives median / p95 / p99 / population SD. For three to five trials the percentiles are the observed maximum. Treat all tails as descriptive. Request counts and sizes are in distributions.csv. For the API and import rows below, bytes on the wire and server middleware times where available are in the phase-specific JSONL and CSV files.

| Windows | Operation | Samples | Base | Candidate |
|---|---|---|---|---|
| 1000 | api.group.miss | 3 / 3 | 26.4 / 31.3 / 31.3 / 2.39 | 7.78 / 7.82 / 7.82 / 0.11 |
| 1000 | api.group.repeat | 20 / 20 | 1.31 / 1.61 / 1.68 / 0.13 | 0.92 / 1.44 / 1.50 / 0.23 |
| 1000 | api.group_tv.miss | 3 / 3 | 47.9 / 52.1 / 52.1 / 5.39 | 6.84 / 7.78 / 7.78 / 0.52 |
| 1000 | api.stats.repeat | 4 / 4 | 28.8 / 30.6 / 30.6 / 1.02 | 4.72 / 4.90 / 4.90 / 0.09 |
| 1000 | import.preview1_200 | 4 / 4 | 58.4 / 71.1 / 71.1 / 11.7 | 22.8 / 46.4 / 46.4 / 15.2 |
| 1000 | import.new25_200 | 3 / 3 | 125 / 135 / 135 / 16.9 | 34.4 / 38.1 / 38.1 / 2.03 |
| 1000 | job.enqueue4_s1.terminal | 3 / 3 | 801 / 811 / 811 / 13.0 | 713 / 720 / 720 / 7.94 |
| 1000 | job.enqueue4_s1.remaining | 3 / 3 | 66.5 / 85.1 / 85.1 / 9.36 | 18.5 / 23.2 / 23.2 / 3.79 |
| 5000 | api.group.miss | 3 / 3 | 148 / 167 / 167 / 10.7 | 22.4 / 22.9 / 22.9 / 0.26 |
| 5000 | api.group.repeat | 20 / 20 | 0.84 / 1.13 / 1.29 / 0.16 | 0.84 / 1.23 / 1.24 / 0.20 |
| 5000 | api.group_tv.miss | 3 / 3 | 210 / 302 / 302 / 49.5 | 15.8 / 16.2 / 16.2 / 0.24 |
| 5000 | api.stats.repeat | 4 / 4 | 169 / 171 / 171 / 4.47 | 27.3 / 28.4 / 28.4 / 0.97 |
| 5000 | import.preview1_200 | 4 / 4 | 326 / 352 / 352 / 20.9 | 57.9 / 71.9 / 71.9 / 8.57 |
| 5000 | import.new25_200 | 3 / 3 | 599 / 604 / 604 / 8.74 | 147 / 157 / 157 / 10.9 |
| 5000 | job.enqueue4_s1.terminal | 3 / 3 | 1,736 / 2,144 / 2,144 / 224 | 966 / 975 / 975 / 23.4 |
| 5000 | job.enqueue4_s1.remaining | 3 / 3 | 407 / 456 / 456 / 49.0 | 55.9 / 97.3 / 97.3 / 19.7 |
| 10000 | api.group.miss | 3 / 3 | 340 / 474 / 474 / 64.8 | 75.7 / 96.1 / 96.1 / 10.1 |
| 10000 | api.group.repeat | 20 / 20 | 1.00 / 1.27 / 1.27 / 0.14 | 1.50 / 2.49 / 2.68 / 0.46 |
| 10000 | api.group_tv.miss | 3 / 3 | 537 / 601 / 601 / 46.6 | 63.5 / 64.2 / 64.2 / 2.71 |
| 10000 | api.stats.repeat | 4 / 4 | 350 / 549 / 549 / 87.6 | 81.5 / 89.5 / 89.5 / 4.27 |
| 10000 | import.preview1_200 | 4 / 4 | 591 / 605 / 605 / 6.64 | 137 / 203 / 203 / 35.5 |
| 10000 | import.new25_200 | 3 / 3 | 1,449 / 1,480 / 1,480 / 56.8 | 398 / 401 / 401 / 55.0 |
| 10000 | job.enqueue4_s1.terminal | 3 / 3 | 3,104 / 3,269 / 3,269 / 201 | 1,381 / 1,436 / 1,436 / 69.1 |
| 10000 | job.enqueue4_s1.remaining | 3 / 3 | 879 / 1,037 / 1,037 / 84.9 | 112 / 237 / 237 / 59.4 |
| 10000 | ui.first_cover | 3 / 3 | 6,041 / 6,362 / 6,362 / 223 | 1,834 / 2,094 / 2,094 / 166 |
| 10000 | ui.cards_end | 3 / 3 | 1,820 / 2,044 / 2,044 / 161 | 1,722 / 2,015 / 2,015 / 215 |
| 10000 | ui.members_end | 3 / 3 | 6,885 / 7,307 / 7,307 / 257 | 2,760 / 3,010 / 3,010 / 169 |
| 25000 | api.group.miss | 3 / 3 | 894 / 964 / 964 / 46.9 | 132 / 253 / 253 / 57.0 |
| 25000 | api.group.repeat | 20 / 20 | 0.87 / 1.05 / 1.11 / 0.11 | 0.89 / 1.19 / 1.61 / 0.21 |
| 25000 | api.group_tv.miss | 3 / 3 | 1,525 / 1,542 / 1,542 / 64.0 | 138 / 144 / 144 / 5.30 |
| 25000 | api.stats.repeat | 4 / 4 | 1,001 / 1,073 / 1,073 / 99.8 | 183 / 185 / 185 / 2.79 |
| 25000 | import.preview1_200 | 4 / 4 | 1,563 / 1,690 / 1,690 / 94.9 | 317 / 429 / 429 / 61.0 |
| 25000 | import.new25_200 | 3 / 3 | 8,561 / 9,326 / 9,326 / 578 | 735 / 747 / 747 / 32.5 |
| 25000 | job.enqueue4_s1.terminal | 3 / 3 | 9,982 / 10,144 / 10,144 / 90.1 | 2,419 / 2,514 / 2,514 / 55.0 |
| 25000 | job.enqueue4_s1.remaining | 3 / 3 | 5,370 / 5,377 / 5,377 / 68.9 | 346 / 382 / 382 / 43.1 |
| 50000 | api.group.miss | 3 / 3 | 1,977 / 2,126 / 2,126 / 89.9 | 297 / 314 / 314 / 10.2 |
| 50000 | api.group.repeat | 20 / 20 | 0.95 / 1.30 / 1.34 / 0.15 | 0.93 / 1.33 / 1.64 / 0.20 |
| 50000 | api.group_tv.miss | 3 / 3 | 3,171 / 3,369 / 3,369 / 311 | 287 / 291 / 291 / 2.42 |
| 50000 | api.stats.repeat | 4 / 4 | 1,922 / 2,241 / 2,241 / 191 | 389 / 389 / 389 / 0.82 |
| 50000 | import.preview1_200 | 4 / 4 | 3,332 / 3,468 / 3,468 / 133 | 638 / 667 / 667 / 30.9 |
| 100000 | api.group.miss | 3 / 3 | 3,869 / 4,256 / 4,256 / 219 | 650 / 652 / 652 / 19.4 |
| 100000 | api.group.repeat | 20 / 20 | 0.93 / 1.24 / 1.25 / 0.15 | 1.10 / 1.78 / 2.10 / 0.31 |
| 100000 | api.group_tv.miss | 3 / 3 | 5,542 / 6,251 / 6,251 / 347 | 637 / 676 / 676 / 21.1 |
| 100000 | api.stats.repeat | 4 / 4 | 3,675 / 4,402 / 4,402 / 341 | 830 / 856 / 856 / 19.3 |
| 100000 | import.preview1_200 | 4 / 4 | 6,458 / 6,518 / 6,518 / 68.7 | 1,528 / 1,654 / 1,654 / 87.7 |

| Linux | Operation | Samples | Base | Candidate |
|---|---|---|---|---|
| 1000 | api.group.miss | 3 / 3 | 40.1 / 41.8 / 41.8 / 1.47 | 10.9 / 11.7 / 11.7 / 1.06 |
| 1000 | api.group.repeat | 20 / 20 | 1.15 / 1.42 / 1.78 / 0.20 | 1.41 / 1.92 / 2.04 / 0.25 |
| 1000 | api.group_tv.miss | 3 / 3 | 42.4 / 42.4 / 42.4 / 0.28 | 11.6 / 12.2 / 12.2 / 0.78 |
| 1000 | api.stats.repeat | 4 / 4 | 39.8 / 64.3 / 64.3 / 12.2 | 6.97 / 8.14 / 8.14 / 0.57 |
| 10000 | api.group.miss | 3 / 3 | 452 / 452 / 452 / 31.3 | 44.1 / 52.9 / 52.9 / 4.34 |
| 10000 | api.group.repeat | 20 / 20 | 1.12 / 1.44 / 1.77 / 0.20 | 1.26 / 1.66 / 1.92 / 0.24 |
| 10000 | api.group_tv.miss | 3 / 3 | 588 / 654 / 654 / 47.9 | 34.2 / 34.5 / 34.5 / 0.48 |
| 10000 | api.stats.repeat | 4 / 4 | 315 / 433 / 433 / 54.4 | 50.5 / 54.7 / 54.7 / 1.96 |

## Why the work changed

### Logical card pages and statistics

Previously a miss mapped the whole set to cards before applying the offset. A TV filter could require a second pass for other members of matching franchises. SQLite now selects logical keys in order and the handler loads the page's ordinary items and the members needed for its summaries. A qualifying member selects the group. For example, 50 cards at 100k required 59 media and 48 season counters instead of 100,000 media and 80,000 seasons. The TV page went from 140,000 media and 160,000 season rows across two passes to 92 and 128. Basic statistics now aggregate status and progress separately in SQLite with zero mapped media entities. See [SQLite ownership](SQLITE_PERSISTENCE.md).

The following are controlled Release JIT diagnostics on Windows. One warm-up preceded three measured trials. SQL replay consumes rows without hydrating entities. Timings are separate medians and cannot be subtracted to derive serialization cost. Statements include transaction control. Emitted rows count results, including keys and counters, and do not measure rows examined. Allocations are cumulative managed MiB per operation with instrumentation enabled.

| 100k scenario | Handler ms | SQL replay ms | Statements | Emitted rows | Allocated MiB |
|---|---:|---:|---:|---:|---:|
| Grouped | 4,476 → 544 | 1,068 → 527 | 83 → 8 | 190,000 → 161 | 602 → 29 |
| TV grouped | 5,916 → 611 | 1,786 → 596 | 164 → 8 | 310,000 → 285 | 877 → 19 |
| Basic statistics | 4,679 → 891 | 1,439 → 898 | 85 → 5 | 190,002 → 2 | 530 → 8 |
| Flat | 173 → 120 | 167 → 126 | 4 → 4 | 91 → 91 | 0.30 → 0.30 |

SQL still scans extensively. SQLite full-scan steps for basic statistics rose from 289,996 to 379,996. The cost of exact totals, sorting and progress remains visible. Offset pagination, collation, existing indexes and the public contract stay in place. The evidence does not justify changing the page contract. Advanced statistics and taste calculations still have richer input requirements.

**Tradeoff for sequential reads.** At 10k the first 500-card handler median fell from 376 to 115 ms. Across all 14 pages the former eager cache took 377 ms (358–411). Repeating the order query per page took 1,016 ms in the initial candidate. Reusing bounded keys reduced this to 566 ms (543–614), still slower than base. Total allocations fell from 84 to 72 MiB. The final sweep issues 99 statements versus 11 because each requested page needs its own snapshot and hydration. A new arbitrary deep offset can likewise cost more than a slice from the old full cache. Repeated reads of that same page use its cached result.

### Import and enrichment

The single-book preview spent 4,064 ms materializing the 100k library and 2,380 ms building identity indexes in the baseline diagnostic. CSV parsing took 0.051 ms and lookup took 9.6 ms. Restricting the snapshot to compatible categories reduces work before lookup. For finalization the old worker reloaded the library, rebuilt evidence and checked pairs even when no shared evidence existed. At 25k that reload took 1,017 ms, index construction 422 ms and matching 2,932 ms. Releasing claims and invalidating caches together took less than one millisecond. Matching now takes 6.6 ms on this fixture. See [job ownership and safety](JOBS_AND_IMPORT.md).

These separate Release JIT diagnostics use offline input, an isolated queue stub and three trials after warm-up. Finalization is part of worker time. The commit and worker rows count repeated projections separately.

| Workload | Median ms | SQL calls | Mapped media | Allocated MiB |
|---|---:|---:|---:|---:|
| Preview one book at 100k | 6,453 → 1,226 | 81 → 1 | 100,000 → 20,000 | 1,262 → 224 |
| Commit four at 25k | 6,035 → 643 | 51 → 11 | 50,020 → 10,020 | 1,815 → 115 |
| Worker for four at 25k | 6,456 → 1,979 | 58 → 38 | 50,024 → 30,024 | 1,815 → 242 |
| Finalize at 25k | 4,334 → 327 | 25 → 5 | 25,012 → 5,012 | 1,500 → 55 |

The 100k preview read took 4,064 → 739 ms, including 3,619 → 707 ms of SQLite statement lifetime. That counter includes time spent between reads and cannot isolate native CPU. The index took 2,380 → 481 ms. At 25k the four-book commit spent 976 → 207 ms reading, 691 → 108 ms indexing and 11.1 → 5.7 ms reconciling. Persistence itself measured 3.2 → 2.6 ms across the same seven statements. The stub queue call took less than 0.02 ms in each arm. The offline worker still spent about 620 ms on its four titles including throttling.

The preview ranges were 6,340–7,061 and 1,216–1,249 ms. Finalization ranged from 3,944–4,842 and 292–345 ms. A worker requiring collision checks still reads all visible categories. Its initial source snapshot and identity index took 817 and 190 ms respectively. Homogeneous libraries can still require a full category scan. Dense shared roots can still generate many pairs. No network or provider speedup is inferred.

### Flutter loading and profile ownership

Home used to wait for all card pages and a synchronous provisional search index. The recent-activity comparator parsed timestamps repeatedly. A sort now computes keys once per entry while preserving precision, fallback and tie behavior. In seven repeated test-process trials with 10k synthetic rows, index construction fell from 4,685 ms (4,211–5,107) to 191 ms (178–262). JSON decode and model mapping ranges overlapped. There is no basis here for image cache, layout or raster changes.

Home and search share the active pass for one revision. Requests remain serial. The loader advances by raw wire rows, preserves ID order and replaces overlaps. Home publishes the first prefix, then larger prefixes at doubling intervals. Sorting operates on available entries, so later arrivals may move an item. A complete cached view can stay visible while refreshing. Incomplete views show progress, withhold final totals and random selection, and avoid declaring a filtered category empty. With page two blocked by a test barrier, the five compact sections exposed 0 entries before and 150 after. Both had 150 at completion.

A late failure leaves usable cards visible. Retry continues from the failed offset. Only complete cards enter the completed Home cache. The member pass and index construction can recover independently, and an incomplete search miss cannot automatically trigger remote lookup. A profile or library revision change cancels requests and discards cursors. Late completions cannot publish into the new session. Separate HTTP requests still lack a cross-page database snapshot. Deduplication cannot recover an omitted row from an unannounced concurrent mutation.

## Reproducing the comparison

Use an isolated clone or registered worktree for each implementation, a distinct output directory per published build and a new synthetic data root per mutable run. Begin at `e64221257a01c6e55ce3eccc03f1c62b3ae0ea03` and compare against the Phase 5.1 integration. The retained local run identifier is `phase51/e642-01`. The external run bundle contains the exact executable probes, generator, manifests and raw samples. Use the script paths relative to that bundle, substituting new registered fixture roots in the allowlists. No production library, remote provider or credential is needed.

1. Match the toolchain and resource settings. The reference host ran Windows 11 Pro build 26300, Ryzen 5 2600 (6 cores, 12 threads), 16 GiB RAM, GTX 1660 SUPER at 1920 × 1080 and 144 Hz on Balanced power. Application and fixture files lived on the C drive SATA SSD, with evidence on a separate H drive SATA HDD. Linux ran inside Ubuntu 24.04 on WSL2 with four logical CPUs, about 3.8 GiB and ext4. Its measurements include VM scheduling. Compare each platform to itself.
2. Use .NET SDK 10.0.405, .NET 10.0.16, Flutter 3.50.1 and Dart 3.14.0. Publish the existing server project with `dotnet publish MediaTracker.Server/MediaTracker.Server.csproj -c Release -r win-x64 -o <new-output>` and the equivalent `linux-x64` command within the guest. Keep the project's NativeAOT settings. Use `flutter pub get --offline --enforce-lockfile` before `flutter build windows --release --no-pub`. On this Windows host prefix each heavy command, including the WSL invocation and benchmark batches, with `C:/Users/Admin/AppData/Local/BuildMgr/buildmgr.exe run --agent codex`. Wait for the shared queue. The Windows job envelope also covers the observers. It does not impose a CPU ceiling inside the guest.
3. Let the server create an empty synthetic schema. Run `before/seed.py` once for 1k, 5k, 10k, 25k, 50k and 100k. Check SQLite integrity and foreign keys. Copy the closed databases and the 256 generated cover files before any reads or imports. Verify SHA-256 identity between base and candidate at each size. Keep separate profiles for client, differential and import probes. Launch headless servers with the fixture-specific data directory on random loopback ports. Shutdown must acknowledge and close the listener.
4. Reproduce the Phase 5.0 mix with no random draws. Cycle book, manga, anime series, non-anime series and film. Four of every ten rows share one confirmed franchise, yielding 70% as many logical cards as raw titles. Each series has two seasons of 12 episodes. Each title has a linked source, description and history. Notes, quotes and pending candidates occur every 7th, 11th and 53rd row. The search token Orchid appears on every 100th row. Dates use the 2022 epoch plus `(17389 * i) % 140000000` seconds. Synthetic covers are highly compressible. This fixture does not predict unique-photo decode costs or a homogeneous library.
5. Run the same `controlled.py` and `batch.py` with the respective phase roots. Run A before D at each size. For small Windows API probes through 10k, wait 3.6 seconds for normal startup trimming. Record the first use, then repeated hits, then three distinct sort spellings with equivalent order. Each ordinary grouped hit sample contains 20 requests and basic statistics has four repeats. Keep a deep offset of half the library, a 50-row page and a separate 500-card search-field pass. A page-key miss may reuse a cached filtered total. First use is process-local, with no attempt to evict the filesystem cache.
6. In offline mode, send alternating single-book and 250-book Goodreads previews with one warm-up and four trials. Through 25k also send 25 new books and the same 25 again, then independent four-book completion jobs with one and four draining subscribers. Use three measured trials after warm-up. Measure cancellation separately and exercise saturation at 1k. Linux uses serial and barrier-synchronized pairs of 25-title requests, with five measured trials per width. The end-to-end job timer runs from commit request to Completed. Inspect `progress.csv` for the event timeline.
7. For Flutter, use a verified isolated Windows profile and the loopback proxy in `b/run.py` with four launches on a running server. Exclude launch zero from warm medians. Preserve complete page counts and response sizes. Use the first cover request as evidence of client demand. It cannot certify first paint. The separate widget probe holds the second page and member requests with asynchronous barriers. Compare identical test builds only within that diagnostic.
8. Compare complete response hashes, row counts, status and total headers for each request. `equivalence.py` adds a 1k fixture with unconfirmed groups, repeated titles, null values, original and alternative titles and non-ASCII aliases. It compares all sort aliases in both directions, filters, out-of-range pages, assembled slices and both counting modes. Instrumented Release JIT probes measure statement counts, emitted rows, materialized media, allocated managed bytes and stage timings separately from published results. SQL replay consumes rows without entity hydration. The fixed Phase 5.0 SQL samples alone do not describe the new query paths.

Retain all attempts. Use medians, population standard deviations and nearest-rank p95 and p99. With these sample sizes tail estimates often coincide with the maximum. Use them as observations only. Separately report invalidated attempts, background utilization, sampled process memory and end-to-end response size. Do not equate private commit, managed allocations and resident memory. Keep the timing budgets informational until independent repeated runs establish host variance.


The six seed databases occupied 2,772,992, 13,041,664, 25,899,008, 64,389,120, 128,634,880 and 257,736,704 bytes respectively. See `before/datasets.jsonl` in the retained bundle for SQLite version, complete hashes and row counts. The 100k grouped, grouped TV and basic statistics responses measured 86,546, 88,460 and 311 bytes respectively in both builds.

## Verification and roadmap

### Correctness

- Compare status, total, row count and complete payload hashes for 188 requests at each of six Windows and two Linux sizes. All 1,504 paired responses matched. An additional 198 Windows requests matched on the mixed 1k fixture, including exact slices of the reference order and both statistics settings. All 104 traced handler outputs matched across base and both query variants.
- Ordered suggestions and matching evidence agreed across 400 franchise scans, 729 proposal subsets and 1,536 duplicate comparisons. The focused suites passed 48 query cases, 256 import and job cases and 109 Flutter cases. These counts overlap the integrated suites.
- New and duplicate 25-title batches preserved their requested counts. Each 1k queue saturation trial admitted 30 of 32 pending jobs and retained the remaining persisted titles. Both revisions finished with 1,576 records. The 5k, 10k and 25k Windows import fixtures each gained 180 titles. Each Linux fixture gained exactly 450 after serial and paired writers. Cancellation, rejection and retention checks ran on isolated stores.
- Both platforms ran published Release NativeAOT binaries. The publishers emitted analysis warnings including FluentValidation AOT and Windows Serilog trim warnings. Existing warning policy, project settings and package versions were retained. No golden regeneration was requested.

### Engineering gate

`task gate` passed on `4b722008f4f878000a4583d05bb98b42ff419cae`. The first run failed only .NET formatting. The follow-up commit corrected whitespace in four regression test files and preserved all tokens. The complete rerun passed Release build, OpenAPI freshness, coverage checks, architecture guards, both formatters, localization generation checks, script analysis and 52 Python tests.

The deterministic backend suite passed 985 tests with two Linux-only AppImage cases skipped on Windows. Flutter analysis found no issues. The raw Flutter run had 1,513 passes, one skip and three golden failures. The gate verified byte-identical image pairs for the three allowed Phase 3.3 differences in `media_detail_view.png`, `09_settings_import.png` and `10_media_detail_view.png`. No new failures were accepted. The separate dependency audit passed NuGet advisories, Flutter advisories across 145 versions and secret heuristics. Dependency drift was informational.

### Limits and excluded runs

Both first 100k timing attempts were invalidated for host contention. The first baseline API and preview batches averaged 47% and 54% host CPU. The first candidate batches averaged 46% and 41%. Timings in the paired tables use fresh copies for both repeats. The retry controller required CPU below 25% and free memory above 2.1 GB before starting, with five consecutive samples on the candidate API retry. The import controller released the slot during sustained host load and requeued with the same single-sample precheck as base. Host CPU includes the application. Disk activity warnings and background load were present even in accepted runs. Small changes and single first-use differences should be treated as inconclusive. The retained distributions label excluded series INVALID.

BuildMgr queue timeouts affected the dependency audit and 100k repeat. Both were requeued. The repeat also yielded a reduced 35% slot before starting. An attempted repeat stopped before server startup because a probe allowlist omitted the new fixture path. After verifying the untouched seed hash, the controller retried with that exact registered path added. The API repeat averaged about 36% host CPU, higher than the 27% reference. The preview repeat began in a Balanced slot at 18% host CPU and averaged 30% versus 21% on base. Difficulty reproducing low background utilization limits the precision of the comparison.

The original UI harness lacked a GPU helper and stopped before the first baseline client launch. A fresh profile ran the corrected probe. One baseline jobs stream timed out after the media transfers. Both arms completed all eight launches in total. The first launch was slow in both arms. The initial card request started at 11.89 s on base and 28.27 s on the candidate. The first cover request began at 17.31 and 28.83 s respectively. These are isolated observations with most of that time preceding library traffic. No cold-start improvement is claimed.

The warm first cover request ranged from 5.82–6.36 s before and 1.69–2.09 s after. The initial candidate launch requested a cover before the second card page returned. Warm candidate launches had already received 14, 13 and 14 pages respectively by that point. The widget barriers demonstrate useful partial state when later pages stall. The proxy cannot identify actual frame presentation, GPU waits, layout or paint cost.

**Client memory increased.** Warm peak private commit rose from 375 to 504 MiB and the last sampled private commit from 332 to 466 MiB. Median peak working set increased from 243 to 363 MiB. Median cover requests per warm launch rose from 25 to 38. Cumulative process CPU at the final sample fell from 17.1 to 6.1 seconds, over a shorter observation period. The measurements do not isolate allocation ownership, garbage collection or retention after prolonged use. Do not infer a leak, change cache budgets or extrapolate these figures to photographic covers.

Two early diagnostic widget runs lacked locale setup or fake-time event delivery. Both were excluded and replayed with identical corrected fixtures. Two initial Flutter assertions and a required author missing in a backend test fixture were corrected before successful focused verification.

### Phase 5 priorities after 5.1

1. Reproduce the client memory increase and cover churn with real-size synthetic photographs, repeated navigation, explicit frame timing and an equal-duration idle interval. Separate transient preview objects, complete index ownership and retained decoded images. Preserve the blocked-page and retry tests.
2. Profile uncached deep grouped offsets, large single franchises and complete card sweeps alongside first-page latency. Separate the cost of ordering, exact counts and per-page hydration. Check advanced statistics independently. Preserve the offset API and differential oracle.
3. Test homogeneous import libraries and dense franchise evidence. Measure worker collision reads and category scans before considering changes to identity selection. Retain mutation, rollback, cancellation and offline controls.

These investigations can proceed independently in separate worktrees. Serialize builds and heavy runs, then repeat cross-platform verification. Treat exact payloads, transaction safety, session ownership and terminal progress as hard gates. Use latency distributions, throughput and process memory as informational baselines until repeated matched trials establish reliable tolerances. No startup or runtime memory tuning is part of this phase.
