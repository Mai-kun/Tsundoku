# Organizing a library and following progress

These workflows cover Packages B, C and D of the Phase 8 audit. [Core data safety](CORE_WORKFLOWS.md) continues to apply. Existing libraries need no migration.

## Library and discovery

- **F02a, F02b, F12c**. Choose individual cards on Home, then add the selection to an existing manual list. A grouped card does not select its members. Counts represent confirmed membership, including existing links. Stopping lets the current request finish. Retrying omits confirmed IDs. Check section grouping at both 40 and 41 results and reopen Home after changing grouping or its row limit.
- **F06b, F06c, F13c**. Preview smart rules before saving. The server evaluates the same rules in 256-row batches and returns the count and up to four covers. A failed preview has no confirmed count. Tags are editable on creation and after details load. A blank edit clears tags, an untouched field keeps the original encoding. Separate tags with commas or line breaks. Existing tags containing commas use one entry per line. Settings search also recognizes blur and quote layout terms.
- **F06b**. A pending duplicate conflict hidden from the saved list also stays out of its preview count, limit and covers. An empty conflict array does not hide a record.
- **F03b, F07a**. A partial search keeps successful results and offers a retry for affected categories. A failed catalog request can surface even when optional rating data is unavailable. An unrecognized LiveLib page can still look empty. Related works use compatible source identities first and reject ambiguous title matches.
- **F04d**. In Recommendations, explicitly load or refresh suggestions from the enabled source for the work. Movies and TV use TMDB, anime and manga need an AniList ID, and games use RAWG. A failed refresh leaves the previous suggestions available. Open a confirmed library match or inspect the external preview. Cached recommendations can still be read offline.
- **F07b, F07c**. Compare proposed franchise members with the current group. Return removed members to their draft positions before saving. The UI cannot reconstruct the split when an older server omits member IDs.
- **F08b, F08c, F08d**. Review accepted and rejected custom-file rows before committing. CSV positions refer to logical data records and JSON positions to zero-based indices. Search Settings for the file source. Use Goodreads or Letterboxd CSV, MyAnimeList XML or JSON (including gzip), Shikimori XML or JSON, or the custom file path as appropriate. Letterboxd assumes watched films. Do not use a watchlist, which can have the same columns as a watched export. Steam accepts JSON only.

## Goals, progress and statistics

- **F05c, F11e, F11g**. Both history pickers send local midnight and the next local midnight converted to UTC. The upper endpoint is exclusive. Older servers can fall back to the date. Calendar deadlines refresh on return after changes. Season progress determines the catch-up count. Only unambiguous continuous episode numbering is shifted. The public schedule retains source numbering.
- **F11d, F11f**. Open the selected year to pick another year in 1900–2200. Edit the existing goal to keep its ID. Completion year and release-year conditions are separate. Existing smart-rule semantics still apply, including the treatment of unknown release years. Editing the target does not rebuild other filters.
- **F11a, F11b, F11c, F12d**. Streaks and the activity map share event days with a completion-date fallback. Drops without a measurable total still contribute reasons. Novel chapters and manga chapters have separate labels and a shared reading award. A chapter count alone does not establish a reading time.
- **F12a, F17b, F17d**. Triage continues through active records beyond the first 500. Retry a failed page at its offset. The selected statistics scope has a moving check and accessibility state. Oversized labels stack vertically.

## Interaction and feedback

- **F14c, F13a, F15b**. Use Shift+F10 or the menu key on a focused card. The source-default cover command removes the manual override and reads the effective blur from the response. Gallery actions are available by touch.
- **F01a, F15a, F15d, F17c**. System Back dismisses the top dialog or anchored popover before navigating through page history. Check the narrow editor actions, status header and saved-profile controls at 320 and 360 logical pixels. Standard date pickers follow the app language.
- **F14d, F13d**. Wide headers show Back and Forward when history is available. The unavailable direction is disabled. On Android the icon picker explains that the preference applies to the desktop app.
- **F16c, F16d, F13b**. A saved address must pass validation before activation. Invalid credentials and a denied sources operation require different remedies. Removing the active profile prompts selection. Closing a remote client leaves the server running.
- **F10a, F16e**. A manual metadata refresh needs the matching terminal job and a fresh detail read for confirmed success. A cancellation request can still be pending or unverified. Retry after confirmation that work remains active. A missing job does not establish success.
- **F18c, F18d**. Reuse first-run settings in the same session and retry a failed path check. Home distinguishes waiting for cards, a loaded empty library and a restricted result. Search and import are available on an empty library.

## Compatibility

- New endpoints are `POST /api/lists/preview` and `PUT /api/goals/{id}`. Existing history calls remain valid. Preview and goal edits require a compatible server.
- Search can return `X-Tsundoku-Search-Failures` with category and source identifiers. Metadata refresh can return `X-Job-Id`. Both retain the previous response bodies. Clients cannot infer a specific refresh success from a response without a job ID.
- Verify with disposable offline libraries. Check both locales, interrupted requests, stale results after a profile change, and manual versus computed membership. Never use a real library for failure injection.
