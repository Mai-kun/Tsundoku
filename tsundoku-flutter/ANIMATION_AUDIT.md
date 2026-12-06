# ANIMATION_AUDIT — аудит анимаций интерфейса Tsundoku

> Сгенерировано `scripts/audit_animations.dart` 2026-12-07 00:37. Диагностический отчёт — только чтение.
Runtime-аудит: результаты предыдущего `--runtime` прогона (для обновления запустите `--runtime`).

## Сводка

| Метрика | Значение |
| --- | --- |
| Dart-файлов просканировано | 233 |
| Из них оверлеи/меню/модалки | 43 |
| Условных веток виджетов проанализировано | 3152 |
| Интерактивных виджетов найдено | 218 |
| … с анимацией (Animated*/Transition/контроллер) | 53 |
| AnimationController / неявных анимаций / явных Transition | 8 / 96 / 19 |
| 🟢 Исключено: внутри виртуального скролла | 4 |
| 🟢 Исключено: текстовые поля | 0 |
| 🟢 Исключено: технические обёртки | 69 |
| 🟢 Исключено: листовой контент (Text/Icon/спиннеры) | 53 |
| 🟢 Исключено: перестройка компоновки без стилизации | 14 |
| 🟢 Исключено: встроенная анимация Material | 10 |
| 🟢 Исключено: навигация с route-переходом | 0 |
| 🟢 Исключено: без смены визуального состояния | 94 |
| 🔴 Оверлеи/аккордеоны/контроллеры без анимации или с утечкой | 68 |
| 🟡 Интерактивные поверхности/сборки без анимации | 0 |
| 🎯 Оценка здоровья анимаций | 5/100 |
| Рантайм: замечаний flutter analyze | 0 (ошибок 0, предупреждений 0, info 0) |

## 🔴 Панели и модалки/поповеры без анимации, утечки контроллеров

| Файл | Строка | Тип | Проблема | Детали |
| --- | --- | --- | --- | --- |
| `features/goals/create_goal_modal.dart` | 316 | overlay | Условная ветка «_tab == 'templates'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_tab == 'templates'` |
| `features/goals/create_goal_modal.dart` | 524 | overlay | Условная ветка «_error.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error.isNotEmpty` |
| `features/goals/create_goal_modal.dart` | 562 | overlay | Условная ветка «_tab == 'custom'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_tab == 'custom'` |
| `features/import-media/import_preview_modal.dart` | 652 | overlay | Условная ветка «_searchQuery.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_searchQuery.isNotEmpty` |
| `features/import-media/import_preview_modal.dart` | 769 | overlay | Условная ветка «visible.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `visible.isEmpty` |
| `features/import-media/import_preview_modal.dart` | 834 | overlay | Условная ветка «_error != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error != null` |
| `features/import-media/import_preview_modal.dart` | 1145 | overlay | Условная ветка «item.sourceListName.trim().isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `item.sourceListName.trim().isNotEmpty` |
| `features/import-media/import_preview_modal.dart` | 1151 | overlay | Условная ветка «item.sourceSiteName != null && item.sourceSiteName!.trim().isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `item.sourceSiteName != null && item.sourceSiteName!.trim().isNotEmpty` |
| `features/import-media/import_preview_modal.dart` | 1158 | overlay | Условная ветка «isExact» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isExact` |
| `features/import-media/import_preview_modal.dart` | 1171 | overlay | Условная ветка «isProbable» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isProbable` |
| `features/import-media/import_preview_modal.dart` | 1198 | overlay | Условная ветка «isProbable && matchedTitle.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isProbable && matchedTitle.isNotEmpty` |
| `features/import-media/import_preview_modal.dart` | 1537 | overlay | Условная ветка «expanded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `expanded` |
| `features/lists/create_list_modal.dart` | 263 | overlay | Условная ветка «widget.list == null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.list == null` |
| `features/lists/create_list_modal.dart` | 442 | overlay | Условная ветка «_listType == 'smart'» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_listType == 'smart'` |
| `features/lists/create_list_modal.dart` | 482 | overlay | Условная ветка «_error != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error != null` |
| `features/search-external/search_modal.dart` | 1258 | overlay | Условная ветка «_creatorFilter != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_creatorFilter != null` |
| `features/search-external/search_modal.dart` | 1336 | overlay | Условная ветка «isAdded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isAdded` |
| `features/search-external/search_modal.dart` | 1426 | overlay | Условная ветка «_addError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_addError != null` |
| `features/search-external/search_modal.dart` | 1460 | overlay | Условная ветка «!canSearch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!canSearch` |
| `features/search-external/search_modal.dart` | 1676 | overlay | Условная ветка «!loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!loading` |
| `features/search-external/search_modal.dart` | 1862 | overlay | Условная ветка «isAdded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isAdded` |
| `features/search-external/search_modal.dart` | 1980 | overlay | Условная ветка «result.externalSource != null && result.externalSource!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `result.externalSource != null && result.externalSource!.isNotEmpty` |
| `features/settings/first_run_storage_modal.dart` | 194 | overlay | Условная ветка «_saving» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_saving` |
| `features/settings/first_run_storage_modal.dart` | 221 | overlay | Условная ветка «_loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loading` |
| `features/stale-triage/stale_backlog_modal.dart` | 502 | overlay | Условная ветка «_loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loading` |
| `features/stale-triage/stale_backlog_modal.dart` | 510 | overlay | Условная ветка «stale.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `stale.isEmpty` |
| `shared/ui/button.dart` | 176 | overlay | Условная ветка «widget.loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.loading` |
| `shared/ui/context_menu.dart` | 456 | overlay | Условная ветка «icon != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `icon != null` |
| `shared/ui/context_menu.dart` | 504 | overlay | Условная ветка «isExpanded» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `isExpanded` |
| `shared/ui/context_menu.dart` | 585 | overlay | Условная ветка «icon != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `icon != null` |
| `shared/ui/image_lightbox.dart` | 81 | overlay | Условная ветка «state.caption != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `state.caption != null` |
| `shared/ui/popover_menu.dart` | 237 | overlay | Условная ветка «widget.openOnHover» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.openOnHover` |
| `shared/ui/popover_menu.dart` | 402 | overlay | Условная ветка «optionBuilder != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `optionBuilder != null` |
| `shared/ui/text_field.dart` | 259 | overlay | Условная ветка «entered text slightly left unless compensated. final Widget alignedChild = !widget.multili» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `entered text slightly left unless compensated. final Widget alignedChild = !widget.multili` |
| `views/history_view.dart` | 981 | collapse | Секция «!isExpanded» раскрывается без анимации — добавьте AnimatedSize/AnimatedCrossFade/SizeTransition. | `!isExpanded` |
| `widgets/layout/activity_dropdown.dart` | 394 | overlay | Условная ветка «pendingCount > 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `pendingCount > 0` |
| `widgets/layout/activity_dropdown.dart` | 411 | overlay | Условная ветка «jobs.jobs.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `jobs.jobs.isEmpty` |
| `widgets/layout/activity_dropdown.dart` | 872 | overlay | Условная ветка «limit.limit <= 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `limit.limit <= 0` |
| `widgets/layout/background_jobs_modal.dart` | 655 | overlay | Условная ветка «pendingCount > 0» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `pendingCount > 0` |
| `widgets/layout/background_jobs_modal.dart` | 783 | overlay | Условная ветка «jobs.pendingMatches.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `jobs.pendingMatches.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 941 | overlay | Условная ветка «visible.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `visible.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 1208 | overlay | Условная ветка «candidates.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `candidates.isEmpty` |
| `widgets/layout/background_jobs_modal.dart` | 1610 | overlay | Условная ветка «index < 4» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `index < 4` |
| `widgets/layout/background_jobs_modal.dart` | 1649 | overlay | Условная ветка «candidate.originalTitle != null || candidate.romajiTitle != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `candidate.originalTitle != null || candidate.romajiTitle != null` |
| `widgets/layout/background_jobs_modal.dart` | 2497 | overlay | Условная ветка «cancellable» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `cancellable` |
| `widgets/layout/background_jobs_modal.dart` | 2558 | overlay | Условная ветка «batch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `batch` |
| `widgets/layout/background_jobs_modal.dart` | 3262 | overlay | Условная ветка «_hovered» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_hovered` |
| `widgets/layout/close_app_modal.dart` | 193 | overlay | Условная ветка «widget.forcePrompt» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.forcePrompt` |
| `widgets/media-detail/cover_manager_modal.dart` | 518 | overlay | Условная ветка «_error != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_error != null` |
| `widgets/media-detail/cover_manager_modal.dart` | 540 | overlay | Условная ветка «covers.isEmpty && (coverUrl == null || coverUrl.isEmpty)» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `covers.isEmpty && (coverUrl == null || coverUrl.isEmpty)` |
| `widgets/media-detail/cover_manager_modal.dart` | 1222 | overlay | Условная ветка «widget.deleting» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.deleting` |
| `widgets/media-detail/detail_sidebar.dart` | 1776 | collapse | Секция «st._detailedExpanded» раскрывается без анимации — добавьте AnimatedSize/AnimatedCrossFade/SizeTransition. | `st._detailedExpanded` |
| `widgets/media-detail/external_detail_modal.dart` | 439 | overlay | Условная ветка «loadingFirst» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `loadingFirst` |
| `widgets/media-detail/external_detail_modal.dart` | 521 | overlay | Условная ветка «!loadingFirst» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!loadingFirst` |
| `widgets/media-detail/external_detail_modal.dart` | 664 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/external_detail_modal.dart` | 678 | overlay | Условная ветка «media.episodes != null && media.episodes!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `media.episodes != null && media.episodes!.isNotEmpty` |
| `widgets/media-detail/fill_missing_modal.dart` | 493 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/fill_missing_modal.dart` | 667 | overlay | Условная ветка «_previewLoading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_previewLoading` |
| `widgets/media-detail/fill_missing_modal.dart` | 680 | overlay | Условная ветка «emptyFields.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `emptyFields.isEmpty` |
| `widgets/media-detail/media_activity_modal.dart` | 310 | overlay | Условная ветка «_loading» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loading` |
| `widgets/media-detail/media_activity_modal.dart` | 326 | overlay | Условная ветка «_loadError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_loadError != null` |
| `widgets/media-detail/media_activity_modal.dart` | 352 | overlay | Условная ветка «_events.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_events.isEmpty` |
| `widgets/media-detail/panels/related_preview_modal.dart` | 227 | overlay | Условная ветка «badges.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `badges.isNotEmpty` |
| `widgets/media-detail/relink_source_modal.dart` | 315 | overlay | Условная ветка «_linkError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_linkError != null` |
| `widgets/media-detail/relink_source_modal.dart` | 466 | overlay | Условная ветка «widget.currentSource != null && widget.currentSource!.isNotEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `widget.currentSource != null && widget.currentSource!.isNotEmpty` |
| `widgets/media-detail/relink_source_modal.dart` | 493 | overlay | Условная ветка «_searchError != null» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `_searchError != null` |
| `widgets/media-detail/relink_source_modal.dart` | 503 | overlay | Условная ветка «!_canSearch» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!_canSearch` |
| `widgets/media-detail/relink_source_modal.dart` | 516 | overlay | Условная ветка «!_searching && _results.isEmpty» рендерит оверлей без анимации появления/исчезновения — оберните в AnimatedSwitcher/FadeTransition/TweenAnimationBuilder. | `!_searching && _results.isEmpty` |

## 🟡 Интерактивные поверхности и сборки без анимации

_Не найдено._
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