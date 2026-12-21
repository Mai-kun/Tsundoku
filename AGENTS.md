# Parallel development and centralized verification

The lead orchestrator owns the integrated result. Before starting work, committing or integrating, follow the [atomic commit workflow](SKILL.md#atomic-commits) and [workspace lifecycle](SKILL.md#workspace-lifecycle).

## User interface changes

Before implementing user-facing UI, read [the canonical design system](docs/UI_DESIGN_SYSTEM.md). Inspect existing components, reuse equivalent controls and semantic tokens, and fix shared behavior at its source. Avoid arbitrary gaps, screen-local button styling, fixed branding, decorative containers and duplicate interactions. A new component or variant needs a distinct purpose. Check accessibility, density, responsive behavior and consistency against adjacent screens before integration.

## Plan the batch

Inspect Git state and current code first. Preserve existing changes. Discard obsolete findings. Before implementation, record a dependency graph with each task's prerequisites, shared interfaces, exclusive file owner, acceptance criteria and verification needs. Assign one owner to conflicting edits or sequence them.

Prefer coherent batches. Run independent analysis and implementation concurrently. Size the team to the work and available slots. Typical allocations are 1–3 agents for small tasks, 4–6 for medium tasks, 8–12 for large batches and up to 20 for independent audits. These are guidelines. Skip unnecessary delegation and use waves when capacity is limited.

## Divide ownership

- Give each agent an isolated registered workspace. Agents investigate causes, plan and implement assigned changes, write regression tests, review source and draft documentation. They may inspect Git and perform lightweight read-only static analysis concurrently.
- Agents submit the patch or provisional SHA, dependencies, risks, assumptions, proposed commands and expected results to the lead. When reproduction is required, submit the failing test first and wait for the lead's baseline evidence before correcting production code.
- **Only the lead authorizes and executes** dependency restoration, compilation, NativeAOT publication, Flutter, Android and Docker builds, backend, Flutter and integration tests, expensive formatters, benchmarks, soaks and gates. Subagents must never enqueue builds or tests independently, including through BuildMgr.

## Verify and integrate

1. Review each diff as it arrives. Combine compatible requests in one verification queue. Reuse compatible artifacts and isolate incompatible outputs. Preserve before-and-after evidence against exact revisions. Mark unexecuted checks as pending.
2. On local Windows use `C:/Users/Admin/AppData/Local/BuildMgr/buildmgr.exe run --agent codex PROGRAM ARG...` in the project directory for heavy local builds and applicable tests, including local WSL builds. Keep the balanced default and resource limits, limit WSL workers and never nest managers. Run lightweight inspection and ordinary measurements of prebuilt artifacts directly. Keep heavy stress tests managed. Follow launcher admission messages, inspect actual blockers before resubmitting and record queue and execution times separately. Keep heavy workloads from competing regardless of agent count.
3. Return failures and logs to the responsible owner. Correct the cause and rerun affected checks. Continue unrelated work. Candidate commits remain provisional until the lead reviews each diff and its passing centralized verification. Integrate verified changes incrementally in dependency order, preserving ancestry. Keep unrelated work in separate Conventional Commits.
4. Run one final integrated `task gate` on the complete engineering batch. Avoid duplicate full suites. Preserve the actual gate status. A successful targeted retry cannot change a failed gate result. Keep experiments and unverified changes out of `dev`. Never rewrite Git history. Push only with explicit user authorization.

## Protect release automation

Keep atomic Conventional Commits accurate. Use `feat` for features and `BREAKING CHANGE` only for genuine incompatibilities. Determine the expected increment from the actual workflow and commit range. Preserve automatic version calculation, release tag creation and release triggers. Never choose the next release version, create tags manually, introduce another versioning system or increment version files unless existing automation explicitly requires a file change.

Treat pushing to `main` as authorizing a release. Never merge into or push to `main` without explicit owner authorization. Never trigger publication for local verification or change the workflow to accommodate a development batch.

## Close the batch

Register temporary resources before creation. Keep evidence outside the checkout. Only the lead may clean up. Confirm agents stopped, ancestry, cleanliness including ignored files, process and handle checks, and evidence retention. Remove only verified disposable outputs, workspaces and safely integrated temporary branches. Preserve historical, unknown, dirty, active and unintegrated resources. Run the recovery sweep after interruption. Never access or delete production data, `Databases/`, user configuration or recovery snapshots.

Report the graph, owners, actual concurrency, completed and deferred work, accepted SHAs, centralized checks, BuildMgr timing where available, integrated gate result, remaining risks and cleanup manifest. Link raw evidence instead of duplicating logs.
