# ANIMATION_AUDIT — аудит анимаций интерфейса Tsundoku

> Сгенерировано `scripts/audit_animations.dart` 2026-11-28 05:00. Диагностический отчёт — только чтение.
Runtime-аудит: результаты предыдущего `--runtime` прогона (для обновления запустите `--runtime`).

## Сводка

| Метрика | Значение |
| --- | --- |
| Dart-файлов просканировано | 229 |
| Из них оверлеи/меню/модалки | 41 |
| Условных веток виджетов проанализировано | 2760 |
| Интерактивных виджетов найдено | 209 |
| … с анимацией (Animated*/Transition/контроллер) | 39 |
| AnimationController / неявных анимаций / явных Transition | 4 / 67 / 8 |
| 🟢 Исключено: внутри виртуального скролла | 3 |
| 🟢 Исключено: текстовые поля | 0 |
| 🟢 Исключено: технические обёртки | 71 |
| 🟢 Исключено: листовой контент (Text/Icon/спиннеры) | 48 |
| 🟢 Исключено: перестройка компоновки без стилизации | 13 |
| 🟢 Исключено: встроенная анимация Material | 8 |
| 🟢 Исключено: навигация с route-переходом | 0 |
| 🟢 Исключено: без смены визуального состояния | 89 |
| 🔴 Оверлеи/аккордеоны/контроллеры без анимации или с утечкой | 61 |
| 🟡 Интерактивные поверхности/сборки без анимации | 36 |
| 🎯 Оценка здоровья анимаций | 5/100 |
| Рантайм: замечаний flutter analyze | 0 (ошибок 0, предупреждений 0, info 0) |

## 🔴 Панели и модалки/поповеры без анимации, утечки контроллеров

| Файл | Строка | Тип | Проблема | Детали |
| --- | --- | --- | --- | --- |
| `features/goals/create_goal_modal.dart` | 311 | overlay | Условная ветка «_tab == 'templates'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_tab == 'templates'` |
| `features/goals/create_goal_modal.dart` | 513 | overlay | Условная ветка «_error.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error.isNotEmpty` |
| `features/goals/create_goal_modal.dart` | 543 | overlay | Условная ветка «_tab == 'custom'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_tab == 'custom'` |
| `features/lists/create_list_modal.dart` | 263 | overlay | Условная ветка «widget.list == null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.list == null` |
| `features/lists/create_list_modal.dart` | 493 | overlay | Условная ветка «_listType == 'smart'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_listType == 'smart'` |
| `features/search-external/search_modal.dart` | 1301 | overlay | Условная ветка «_creatorFilter != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_creatorFilter != null` |
| `features/search-external/search_modal.dart` | 1380 | overlay | Условная ветка «isAdded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isAdded` |
| `features/search-external/search_modal.dart` | 1470 | overlay | Условная ветка «_addError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_addError != null` |
| `features/search-external/search_modal.dart` | 1501 | overlay | Условная ветка «!canSearch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!canSearch` |
| `features/search-external/search_modal.dart` | 1715 | overlay | Условная ветка «!loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!loading` |
| `features/search-external/search_modal.dart` | 1837 | overlay | Условная ветка «result.coverUrl != null && result.coverUrl!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `result.coverUrl != null && result.coverUrl!.isNotEmpty` |
| `features/search-external/search_modal.dart` | 1900 | overlay | Условная ветка «isAdded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isAdded` |
| `features/search-external/search_modal.dart` | 2018 | overlay | Условная ветка «result.externalSource != null && result.externalSource!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `result.externalSource != null && result.externalSource!.isNotEmpty` |
| `features/settings/first_run_storage_modal.dart` | 187 | overlay | Условная ветка «_saving» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_saving` |
| `features/settings/first_run_storage_modal.dart` | 213 | overlay | Условная ветка «_loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loading` |
| `features/stale-triage/stale_backlog_modal.dart` | 510 | overlay | Условная ветка «stale.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `stale.isEmpty` |
| `features/stale-triage/stale_backlog_modal.dart` | 590 | overlay | Условная ветка «item.coverUrl != null && item.coverUrl!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `item.coverUrl != null && item.coverUrl!.isNotEmpty` |
| `shared/ui/context_menu.dart` | 420 | overlay | Условная ветка «icon != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `icon != null` |
| `shared/ui/context_menu.dart` | 470 | overlay | Условная ветка «isExpanded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isExpanded` |
| `shared/ui/context_menu.dart` | 551 | overlay | Условная ветка «icon != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `icon != null` |
| `shared/ui/image_lightbox.dart` | 75 | overlay | Условная ветка «state.caption != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `state.caption != null` |
| `shared/ui/popover_menu.dart` | 220 | overlay | Условная ветка «widget.openOnHover» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.openOnHover` |
| `shared/ui/popover_menu.dart` | 284 | overlay | Условная ветка «widget.footer != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.footer != null` |
| `shared/ui/popover_menu.dart` | 351 | overlay | Условная ветка «optionBuilder != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `optionBuilder != null` |
| `widgets/layout/activity_dropdown.dart` | 359 | overlay | Условная ветка «pendingCount > 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `pendingCount > 0` |
| `widgets/layout/activity_dropdown.dart` | 368 | overlay | Условная ветка «jobs.jobs.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `jobs.jobs.isEmpty` |
| `widgets/layout/activity_dropdown.dart` | 817 | overlay | Условная ветка «limit.limit <= 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `limit.limit <= 0` |
| `widgets/layout/background_jobs_modal.dart` | 643 | overlay | Условная ветка «pendingCount > 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `pendingCount > 0` |
| `widgets/layout/background_jobs_modal.dart` | 771 | overlay | Условная ветка «jobs.pendingMatches.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `jobs.pendingMatches.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 929 | overlay | Условная ветка «visible.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `visible.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 1116 | overlay | Условная ветка «duplicate == null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `duplicate == null` |
| `widgets/layout/background_jobs_modal.dart` | 1196 | overlay | Условная ветка «candidates.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `candidates.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 1406 | overlay | Условная ветка «index < 4» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `index < 4` |
| `widgets/layout/background_jobs_modal.dart` | 1445 | overlay | Условная ветка «candidate.originalTitle != null || candidate.romajiTitle != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `candidate.originalTitle != null || candidate.romajiTitle != null` |
| `widgets/layout/background_jobs_modal.dart` | 2293 | overlay | Условная ветка «cancellable» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `cancellable` |
| `widgets/layout/background_jobs_modal.dart` | 2354 | overlay | Условная ветка «batch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `batch` |
| `widgets/layout/background_jobs_modal.dart` | 3054 | overlay | Условная ветка «_hovered» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_hovered` |
| `widgets/layout/close_app_modal.dart` | 193 | overlay | Условная ветка «widget.forcePrompt» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.forcePrompt` |
| `widgets/media-detail/cover_manager_modal.dart` | 449 | overlay | Условная ветка «_addMode == _AddMode.url» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_addMode == _AddMode.url` |
| `widgets/media-detail/cover_manager_modal.dart` | 518 | overlay | Условная ветка «_error != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error != null` |
| `widgets/media-detail/cover_manager_modal.dart` | 540 | overlay | Условная ветка «covers.isEmpty && (coverUrl == null || coverUrl.isEmpty)» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `covers.isEmpty && (coverUrl == null || coverUrl.isEmpty)` |
| `widgets/media-detail/cover_manager_modal.dart` | 1219 | overlay | Условная ветка «widget.deleting» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.deleting` |
| `widgets/media-detail/detail_sidebar.dart` | 1770 | collapse | Секция «st._detailedExpanded» раскрывается без анимации — добавьте AnimatedSize/AnimatedCrossFade/SizeTransition. | `st._detailedExpanded` |
| `widgets/media-detail/external_detail_modal.dart` | 439 | overlay | Условная ветка «loadingFirst» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `loadingFirst` |
| `widgets/media-detail/external_detail_modal.dart` | 521 | overlay | Условная ветка «!loadingFirst» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!loadingFirst` |
| `widgets/media-detail/external_detail_modal.dart` | 664 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/external_detail_modal.dart` | 678 | overlay | Условная ветка «media.episodes != null && media.episodes!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `media.episodes != null && media.episodes!.isNotEmpty` |
| `widgets/media-detail/fill_missing_modal.dart` | 493 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/fill_missing_modal.dart` | 667 | overlay | Условная ветка «_previewLoading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_previewLoading` |
| `widgets/media-detail/fill_missing_modal.dart` | 680 | overlay | Условная ветка «emptyFields.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `emptyFields.isEmpty` |
| `widgets/media-detail/media_activity_modal.dart` | 305 | overlay | Условная ветка «_loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loading` |
| `widgets/media-detail/media_activity_modal.dart` | 321 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/media_activity_modal.dart` | 347 | overlay | Условная ветка «_events.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_events.isEmpty` |
| `widgets/media-detail/panels/related_preview_modal.dart` | 110 | overlay | Условная ветка «entry.coverUrl != null && entry.coverUrl!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `entry.coverUrl != null && entry.coverUrl!.isNotEmpty` |
| `widgets/media-detail/panels/related_preview_modal.dart` | 227 | overlay | Условная ветка «badges.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `badges.isNotEmpty` |
| `widgets/media-detail/relink_source_modal.dart` | 315 | overlay | Условная ветка «_linkError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_linkError != null` |
| `widgets/media-detail/relink_source_modal.dart` | 434 | overlay | Условная ветка «providerOptions.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `providerOptions.isNotEmpty` |
| `widgets/media-detail/relink_source_modal.dart` | 466 | overlay | Условная ветка «widget.currentSource != null && widget.currentSource!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.currentSource != null && widget.currentSource!.isNotEmpty` |
| `widgets/media-detail/relink_source_modal.dart` | 493 | overlay | Условная ветка «_searchError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_searchError != null` |
| `widgets/media-detail/relink_source_modal.dart` | 503 | overlay | Условная ветка «!_canSearch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!_canSearch` |
| `widgets/media-detail/relink_source_modal.dart` | 516 | overlay | Условная ветка «!_searching && _results.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!_searching && _results.isEmpty` |

## 🟡 Интерактивные поверхности и сборки без анимации

### `features/edit-media/edit_media_workspace.dart`

- стр. 1038 — `<MouseRegion>` «cover» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `features/edit-media/workspace_window.dart`

- стр. 281 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `features/import-media/import_modal.dart`

- стр. 73 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `features/settings/tabs/sources_tab.dart`

- стр. 1858 — [implicit-no-curve] AnimatedContainer без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `shared/ui/confirm_modal.dart`

- стр. 318 — [implicit-no-curve] AnimatedContainer без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `shared/ui/context_menu.dart`

- стр. 183 — [builder-no-child] ListenableBuilder без child: — каждый кадр пересобирает всё поддерево; вынесите статичную часть в child:.

### `views/lists_view.dart`

- стр. 1258 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/layout/toast_container.dart`

- стр. 466 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 469 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 485 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 488 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/cover_manager_modal.dart`

- стр. 1069 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 1136 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 1186 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 1313 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/detail_header.dart`

- стр. 387 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 390 — [implicit-no-curve] AnimatedSlide без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 443 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 446 — [implicit-no-curve] AnimatedSlide без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/detail_sidebar.dart`

- стр. 628 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 633 — `<GestureDetector>` «${media.covers!.length}» · onTap меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/media_activity_modal.dart`

- стр. 233 — `<GestureDetector>` «yyyy-MM-dd» · onTap меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/season_row.dart`

- стр. 211 — [implicit-no-curve] AnimatedFractionallySizedBox без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/sections/book_edition_section.dart`

- стр. 258 — `<MouseRegion>` «Скопировано» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/sections/cast_section.dart`

- стр. 605 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/sections/creator_section.dart`

- стр. 256 — `<MouseRegion>` «Искать другие работы в базе» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/sections/game_detail_section.dart`

- стр. 377 — `<MouseRegion>` «Снять все» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).
- стр. 820 — `<MouseRegion>` «${widget.page}» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/sections/quotes_section.dart`

- стр. 190 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/sections/trailer_section.dart`

- стр. 111 — [implicit-no-curve] AnimatedContainer без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 121 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/tabs/episodes_tab.dart`

- стр. 1055 — [implicit-no-curve] AnimatedFractionallySizedBox без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.
- стр. 1461 — `<MouseRegion>` «E${episode.number}» · onEnter меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

### `widgets/media-detail/tabs/gallery_tab.dart`

- стр. 621 — [implicit-no-curve] AnimatedOpacity без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/media-detail/tabs/recommendations_tab.dart`

- стр. 115 — [implicit-no-curve] AnimatedScale без curve: — неявно используется Curves.linear, движение выглядит механически; задайте Curves.easeOutCubic или близкую.

### `widgets/stats/top_genres_bar.dart`

- стр. 353 — `<GestureDetector>` «stats.genreCategories.$cat» · onTap меняет состояние без анимации — добавьте AnimatedContainer/AnimatedScale/AnimatedOpacity или InkWell (hover/press transition).

## 🖥️ Runtime-аудит (flutter analyze)

| Уровень | Количество |
| --- | --- |
| error | 0 |
| warning | 0 |
| info | 0 |

_Замечаний нет._
### Замечания рантайма

- flutter analyze: No issues found!

---
_Скрипт ничего не исправляет: см. находки выше. Пересобрать отчёт: `dart run scripts/audit_animations.dart [-- --runtime]`._