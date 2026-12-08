# tsundoku_flutter

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Localization check

Keep user-facing copy in `lib/i18n/{en,ru}/*.i18n.json` and regenerate with
`dart run slang` from this directory. The pre-commit hook checks additions and
edits in staged `lib/**/*.dart` for Cyrillic, inline UI labels, and hardcoded
text in locale branches. It excludes generated Dart under
`lib/shared/i18n/generated` and reads the Git index even if the working copy differs.

Enable the hook from the repository root with `git config core.hooksPath .githooks`.
Run `dart tsundoku-flutter/tool/check_ui_localization.dart --all` from the root
to audit all handwritten Flutter source.

Keep historical provider values and matching patterns in `lib/i18n/legacy/`.
After changing them, run `dart tool/generate_legacy_localization_data.dart` from
this directory. Use `--check` to verify that the generated constants are current.
