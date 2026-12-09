---
name: flutter-agentation-review-feedback
description: >-
  Review all available visual feedback pins and annotations from the running Flutter application,
  display structured feedback details, locate source code, apply code modifications, and mark items resolved.
  Trigger with `/flutter-agentation-review-feedback`, `/review-feedback`, or `/flutter-agentation-fix-feedback`.
---

# MANDATORY AGENT DIRECTIVE — START WORK IMMEDIATELY
DO NOT summarize, describe, or explain the Flutter Agentation workflow or architecture.
DO NOT output conversational filler, tutorials, or guides.

CRITICAL INSTRUCTIONS:
- DO NOT explore, analyze, or list files in the `flutter_agentation` package, `bin/mcp.dart`, or framework internals.
- DO NOT attempt to run or compile the MCP server. The running Flutter app already hosts it.
- DO NOT search for "4747" in the Flutter SDK or package sources.
- YOUR SOLE TASK IS TO RETRIEVE ALL AVAILABLE FEEDBACK, REVIEW IT, AND MODIFY THE USER'S APPLICATION CODE.

## STEP 1: FETCH ALL AVAILABLE FEEDBACK
1. Call `agentation_get_all_pending` if the MCP tool is available. If the tool is unavailable or the call fails, query `http://127.0.0.1:4747/pending` using `curl.exe -fsS --max-time 2` or `Invoke-RestMethod -TimeoutSec 2`. A successful response with `count == 0` is authoritative.
2. If both live methods fail, read `tsundoku-flutter/.flutter_agentation/annotations.json` from the repository root, or `.flutter_agentation/annotations.json` from the Flutter directory. Use only items with `isSubmitted == true` and a status other than `resolved` or `rejected`.

## STEP 2: HANDLE RESULTS

### If No Pending Annotations Are Found (count == 0 or empty list):
Check if there are unsent draft annotations in the response (`unsentCount > 0`):
If `unsentCount > 0`:
Output ONLY the following message and stop immediately (do NOT modify code without permission):
> **No submitted feedback annotations found.**
>
> You currently have **`<unsentCount>` draft annotations** in your running app, but **Auto-Send is OFF** and you have not submitted them to the agent yet.
>
> **How to Submit:**
> 1. In your running Flutter app, tap the **Send button** (paper plane icon with badge `<unsentCount>` on the floating toolbar) or press **S**.
> 2. Once submitted, run `/flutter-agentation-review-feedback` again and the agent will implement your requested changes.
> *(Tip: If you want all feedback sent automatically without manually clicking Send, open Settings > Manage MCP & Webhooks and turn ON Auto-Send).*

Otherwise (both count == 0 and unsentCount == 0):
Output ONLY the following message and stop immediately:
> **No pending visual feedback annotations found.**
>
> 1. Ensure your Flutter app is running (`flutter run`).
> 2. Ensure MCP Connection is toggled ON in your app toolbar.
> 3. Click on any widget in your app and add your feedback note.
> 4. If Auto-Send is OFF, tap the Send button (paper plane icon) to submit.
> 5. Run `/flutter-agentation-review-feedback` again.

### If Pending Annotations Are Found:
Display all active feedback items immediately in a clear review table:

| ID | Target Widget | Source Location | Feedback / Comment |
| :--- | :--- | :--- | :--- |
| `<id>` | `<widgetType>` | `<sourceLocation>` | `<comment>` |

## STEP 3: NAVIGATE TO SOURCE & APPLY FIX IMMEDIATELY
For each feedback item:
1. Open and read the source file specified in `sourceLocation` (e.g. `lib/screens/home_page.dart` at the target line) using `read_file`.
2. Locate the target widget and implement the user's requested visual, styling, or logic changes.
3. Save the file. Flutter Hot Reload immediately reflects the updates on screen.

## STEP 4: MARK RESOLVED & REMOVE PIN FROM RUNNING APP
Once the code change has been applied:
- Call tool `agentation_resolve` with `{"annotationId": "<id>", "summary": "<summary of fix>"}`
- If the MCP tool is unavailable, send `PATCH` to `http://127.0.0.1:4747/annotations/<id>` with `{"status":"resolved"}` as JSON. If the app is offline, report that the pin still needs to be resolved in the app.
- After a successful update, confirm the annotation ID is absent from the pending results.
- Present a concise summary with clickable file links: `[FileName.dart](file:///path/to/file#Lline)`.
