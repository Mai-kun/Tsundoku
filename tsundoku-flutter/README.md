# Tsundoku Flutter client

## Navigation, layout and data ownership

- The router in [app.dart](lib/app/app.dart) owns the navigation history and route scrolling. A detail view reports a selected tab to the router. For the matching route and item, the router replaces the current entry without dropping the forward stack. Use the tab's wire value. Missing or unknown media tabs open Overview.
- [AppShell](lib/widgets/layout/app_shell.dart) lays out one required body, the header, navigation and list picker. The route supplies its padding and scroll view. The app stacks the lightbox, toasts and context menu above the routed content in that order. Test fixtures own any extra wrappers needed to render a standalone view.
- Home passes grouped data to [MediaGrid](lib/widgets/media-grid/media_grid.dart). Exercise grouped headings, counts and card actions through Home and the grid used by the app.
- The [API](lib/shared/api/api.dart) and detail payload use the shared [LinkedSource](lib/shared/types/models.dart) decoder. An empty list means no sources. While showing an initial card, wait for the full detail response. A missing or null list on an older response triggers the typed fallback fetch. A successful mutation supplies immediate rows, followed by a detail refresh for enriched provider fields. Ignore stale fallback results and completions from a previous server session.

## Regression checks

From this directory, run `flutter analyze` and the focused tests below. Use the repository [verification guide](../docs/TESTS_AND_AUDIT_GUIDE.md) for the full gate and golden baseline policy.

```sh
flutter test --no-enable-impeller test/app/app_integration_test.dart test/views/media_detail_view_test.dart test/views/server_session_views_test.dart test/widgets/media-detail/sections/linked_sources_section_test.dart
flutter test --no-enable-impeller test/views/home_view_test.dart test/widgets/layout/app_shell_test.dart test/widgets/app_shell_create_list_test.dart test/architecture test/goldens
```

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
