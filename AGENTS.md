All Codex agents and subagents must follow the [atomic commit workflow in SKILL.md](SKILL.md#atomic-commits) before starting work, committing or integrating changes.

Use the [resource lifecycle](SKILL.md#workspace-lifecycle) for every orchestrated task. Register each agent and the integration worktree before creation. Keep evidence outside the checkout. Only the orchestrator may release a verified, idle, integrated workspace. Run the recovery sweep after an interruption.
