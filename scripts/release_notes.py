"""Generate GitHub release notes from the commits included in a release."""

import argparse
from pathlib import Path
import re
import subprocess
import sys


STABLE_TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
CONVENTIONAL_SUBJECT = re.compile(r"(?P<type>[a-z]+)(?:\((?P<scope>[^)]+)\))?(?P<breaking>!)?:\s+(?P<summary>.+)")
BREAKING_TRAILER = re.compile(r"^BREAKING[ -]CHANGE:[ \t]*\S", re.MULTILINE)
BREAKING = "Несовместимые изменения"
MAINTENANCE = "Технические изменения"
OTHER = "Другие изменения"
SECTION_BY_TYPE = {
    "feat": "Новые возможности",
    "fix": "Исправления",
    "perf": "Производительность",
    "refactor": "Рефакторинг",
    "revert": "Отменённые изменения",
    "docs": "Документация",
    "build": MAINTENANCE,
    "ci": MAINTENANCE,
    "chore": MAINTENANCE,
    "style": MAINTENANCE,
    "test": MAINTENANCE,
}
MAX_COMMITS = 50


def git(*args: str) -> str:
    return subprocess.run(
        ["git", *args], capture_output=True, check=True, encoding="utf-8",
    ).stdout


def resolve_commit(ref: str) -> str:
    return git("rev-parse", "--verify", "--end-of-options", f"{ref}^{{commit}}").strip()


def previous_tag(target_commit: str, version: tuple[int, ...]) -> str | None:
    candidates = []
    for tag in git("tag", "--merged", target_commit).splitlines():
        match = STABLE_TAG.fullmatch(tag)
        if match:
            candidate_version = tuple(map(int, match.groups()))
            if candidate_version < version:
                candidates.append((candidate_version, tag))
    if candidates:
        return max(candidates)[1]
    return None


def categorize(subject: str, body: str) -> tuple[str, str]:
    has_breaking_trailer = BREAKING_TRAILER.search(body) is not None
    match = CONVENTIONAL_SUBJECT.fullmatch(subject)
    if match:
        kind, scope, breaking, summary = match.groups()
        section = BREAKING if breaking or has_breaking_trailer else SECTION_BY_TYPE.get(kind)
        if section:
            return section, f"**{scope}** — {summary}" if scope else summary
    return BREAKING if has_breaking_trailer else OTHER, subject or "Коммит без описания"


def release_notes(tag: str, target: str | None, repository: str, include_migration_note: bool) -> str:
    version = STABLE_TAG.fullmatch(tag)
    if not version:
        raise ValueError(f"Expected a stable version tag in the form vX.Y.Z, got {tag!r}")
    if not re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9_.-]+", repository):
        raise ValueError("Expected a GitHub repository in the form owner/repo")

    if target is None:
        target_commit = resolve_commit(f"refs/tags/{tag}")
    else:
        target_commit = resolve_commit(target)
        if git("tag", "--list", tag) and resolve_commit(f"refs/tags/{tag}") != target_commit:
            raise ValueError(f"Tag {tag} already points to a different commit")

    base = previous_tag(target_commit, tuple(map(int, version.groups())))
    revision = f"refs/tags/{base}..{target_commit}" if base else target_commit
    fields = git(
        "log", "--no-merges", "--date-order", "--no-show-signature", "--encoding=UTF-8",
        "-z", "--format=%H%x00%s%x00%b", revision, "--",
    ).split("\0")
    commits = list(zip(fields[::3], fields[1::3], fields[2::3]))
    sections = {section: [] for section in (BREAKING, *SECTION_BY_TYPE.values(), OTHER)}

    repo_url = f"https://github.com/{repository}"
    for commit, subject, body in commits[:MAX_COMMITS]:
        section, summary = categorize(subject, body)
        sections[section].append(f"- {summary} ([{commit[:7]}]({repo_url}/commit/{commit}))")

    paragraphs = []
    if include_migration_note:
        paragraphs.append(
            "Пользователям версии на Svelte нужно обновиться вручную. Инструкция по переходу "
            f"и сохранению данных Docker в [документации]({repo_url}/blob/main/docs/docker-and-migration.md)."
        )
    for section, entries in sections.items():
        if entries:
            paragraphs.append(f"## {section}\n\n" + "\n".join(entries))

    if not commits:
        paragraphs.append("Список изменений пуст.")
    elif len(commits) > MAX_COMMITS:
        paragraphs.append(f"Ещё {len(commits) - MAX_COMMITS} можно посмотреть в полной истории коммитов.")
    if base:
        # The desktop update dialog recognizes this GitHub-generated footer format.
        paragraphs.append(f"**Full Changelog**: {repo_url}/compare/{base}...{tag}")
    else:
        paragraphs.append(f"[Полная история коммитов]({repo_url}/commits/{tag})")
    return "\n\n".join(paragraphs) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True, help="Stable release tag such as v1.2.3")
    parser.add_argument("--target", help="Build commit or ref, required before the tag exists")
    parser.add_argument("--repository", required=True, help="GitHub repository in owner/repo form")
    parser.add_argument("--include-migration-note", action="store_true", help="Include the Svelte migration notice")
    parser.add_argument("--output", type=Path, help="UTF-8 Markdown file (defaults to standard output)")
    args = parser.parse_args()

    try:
        notes = release_notes(args.tag, args.target, args.repository, args.include_migration_note)
        if args.output:
            args.output.write_text(notes, encoding="utf-8")
        else:
            sys.stdout.buffer.write(notes.encode("utf-8"))
    except subprocess.CalledProcessError as error:
        parser.error(error.stderr.strip())
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
