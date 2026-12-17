---
name: tsundoku-architecture-and-design
description: Main architecture reference of Tsundoku — .NET 10 NativeAOT server + native Flutter client, configuration files, slang i18n, GenreResolver, Dart tooling — plus the design system and anti-slop rules of the UI.
---

# Tsundoku — Архитектура и дизайн-система

Канонический справочник проекта. Целевой стек: **.NET 10 NativeAOT** сервер + **нативный Flutter Desktop/Mobile** клиент. Node.js/npm из проекта удалены — весь тулинг на чистом Dart.

---

<a id="atomic-commits"></a>
## Атомарные коммиты

Правила обязательны для всех агентов и субагентов. Основная ветка разработки — `dev`.

- Перед работой проверь ветку, HEAD, `git status --short --branch`, `git diff` и `git diff --cached`. Сохрани чужие изменения, включая неотслеживаемые файлы. Если авторство фрагмента неясно, оставь его как есть и сообщи об этом.
- Завершив одну логическую задачу, сразу создай коммит с её регрессионными тестами и документацией. Не копи изменения до конца этапа. Разделяй независимые задачи, форматирование и постороннюю генерацию. Сначала фиксируй зависимости. Формат сообщения — `type(scope): imperative summary`, например `fix(backup): reject incomplete archives`.
- Добавляй только свои пути или фрагменты через `git add -- <path>` или `git add -p`. Проверь весь индекс, секреты, локальные файлы и `git diff --cached --check`. После коммита сверь `git show --stat` и статус. Сохрани команды и результаты проверок. Явно отмечай незавершённые шаги и причины.
- Для параллельной работы каждому агенту выдели отдельный зарегистрированный worktree со своей веткой и индексом. Агент готовит исправление, регрессионные тесты и предварительные коммиты в пределах своей задачи. Передай оркестратору SHA, зависимости, риски и запрос на проверку. Если нужно воспроизвести дефект, сначала передай тест и дождись результата на исходном коде.
- Следуй [правилам централизованной проверки](AGENTS.md#verify-and-integrate). Только оркестратор запускает сборки, тесты и другие ресурсоёмкие проверки. Он проверяет каждый diff и результаты профильных проверок до принятия коммита, объединяет проверенные изменения в порядке зависимостей и запускает итоговый `task gate` на полном наборе изменений. При сбое передай владельцу журнал и повтори затронутую проверку после исправления. Сохрани фактический результат общего запуска.
- Не сбрасывай ветку, не выполняй `git clean`, не перезаписывай чужие файлы, не исправляй старые коммиты через `--amend`, не переписывай опубликованную историю и не применяй force-push.

<a id="workspace-lifecycle"></a>
## Жизненный цикл рабочих каталогов

- Оркестратор работает в отдельном интеграционном worktree. Для каждого агента используй чистый worktree с подтверждённым владельцем. Не запускай двух агентов в одном каталоге. Предпочитай проверенный свободный worktree новому клону.
- До создания worktree, временной среды, профиля или WSL запиши в `reports/<phase>/<run-id>/` задачу, агента, абсолютный путь, ветку, базовый SHA, время создания, владельца, каталог доказательств и условия удаления. Для worktree используй `scripts/workspace_lifecycle.py` из основного `dev` ([руководство](docs/TESTS_AND_AUDIT_GUIDE.md)). Храни журналы и манифесты вне удаляемых каталогов.
- Проверь тесты и SHA агента, изучи diff, интегрируй с сохранением истории, проверь результат на объединённом коде и включи его в `dev`. Дождись остановки агента. Проверь процессы, открытые файлы, Git и сохранность доказательств. Только после этого подтверди `complete`.
- В `finally` при успехе, ошибке сборки, тестов или интеграции и отмене останови только свои процессы, сохрани доказательства и удали только проверенные одноразовые результаты. Используй `guard` для автоматического прохода и `sweep` после аварийного завершения. Сверь отчёт об очистке и итоговый список worktree. Сохраняй грязные, активные, неинтегрированные и неизвестные ресурсы. Неоднозначное удаление требует явного согласия пользователя.

## 1. Архитектура

| Компонент | Технология | Роль |
|---|---|---|
| `MediaTracker.Server` | .NET 10, NativeAOT, ASP.NET Minimal API | REST API, SQLite (`e_sqlite3`), импорт офлайн-баз, внешний поиск/обложки, трей+лаунчер на десктопе, headless-режим (`--no-ui`, `--headless`) для серверных сценариев |
| `tsundoku-flutter/` | Flutter Desktop (Windows/Linux) + Android | Нативный клиент: HTTP-клиент к API, виртуальный скролл библиотеки, статистика, редактор |
| `MediaTracker.Tests` | xUnit + coverlet | Бэкенд-контур тестов (47 файлов) |
| `MediaTracker.Benchmarks` | BenchmarkDotNet | Микробенчмарки + сеялер стресс-БД (`--seed-db`) |
| `MediaTracker.Generators` | Source generators | Кодогенерация сборки |
| `scripts/` | Dart, только SDK (`dart:io/convert/math/ffi`) | 18 скриптов аудита/сборки данных + `sqlite_ffi.dart` |

Сборка: **`./build.sh`** (определяет платформу сам, `--target windows|linux`) — Flutter UI → экспорт и сверка `openapi.json` → NativeAOT → `dist/Tsundoku-Portable/` (на Linux ещё AppImage). CI-релиз запускает общий детерминированный `task gate`, затем тот же скрипт сборки на Linux и Windows. `task openapi` обновляет документ из JIT-хоста по текущим регистрациям API.

## 2. Конфигурация и данные

- **`connections.json`** (клиент) — мульти-подключение к нескольким серверам: список URL/учёток, активное подключение.
- **`settings.jsonc`** в каталоге данных сервера изменяет только `SettingsJsoncStore`. Файл возле Flutter — производная копия для текущего профиля. При изменении настроек соблюдай [матрицу владельцев](docs/SETTINGS_OWNERSHIP.md) и проверяй отказ записи, перезапуск и смену профиля.
- **Серверные данные** — каталог `data-dir` (`--data-dir`): `tracker.db`, обложки, логи `session_*.log`. Агентам запрещён доступ к рабочим данным, `Databases/`, пользовательским настройкам и снимкам восстановления. Для проверок используй изолированные одноразовые данные.
- **Импорт офлайн-баз** — `--import-offline-db`, парсеры AniList/Shikimori/Anixart CSV; теги жанров нормализуются в канонические слаги.

## 3. Локализация — slang

- Типизированные namespaces: `tsundoku-flutter/lib/i18n/en/` и `ru/` (JSON по экранам/компонентам).
- Кодогенерация: `task i18n` обновляет Slang и legacy-данные. `task gate` проверяет обе генерации без изменения рабочих файлов. Использование — `AppLocale`/`t` из `shared/i18n`.
- Жанры локализуются **не строками, а каноническими слагами**: namespace `genres` содержит map `slug → перевод`; контракт защищён `test/shared/i18n/genres_taxonomy_contract_test.dart` (новый слаг без перевода красит тест).

## 4. GenreResolver — канонические слаги

- `MediaTracker.Server/Resources/genres-dictionary.json` — единственный источник таксономии: canonical latin slug + en/ru + алиасы.
- На клиенте `GenreResolver` разрешает slug → метку **Zero-Allocation** (без аллокаций на горячем пути списков/статистики).
- Правило: никаких сырых тегов офлайн-баз в UI — только нормализованные слаги; новый жанр добавляется в словарь + оба i18n-namespace.

## 5. Тулинг — `scripts/*.dart` и Taskfile

- Запуск: `dart run scripts/<имя>.dart` (без pubspec/пакетов; SQLite через `sqlite_ffi.dart` на `dart:ffi` + `e_sqlite3.dll` проекта).
- Основное: `seed_dev_db` (dev-БД), `capture_docs_screenshots` (31 скриншот в `docs/images/`), `audit_runner` → `generate_audit_report` (`docs/AUDIT_REPORT.{md,html}`), `inspect_code_smells`, `security_audit`, `stress_test`, `measure_api_payloads`, `measure_memory`, `run_benchmarks`, `profile_backend`, `inspect_sqlite_health`, `smoke_test_artifact`.
- Полная карта — [docs/TESTS_AND_AUDIT_GUIDE.md](docs/TESTS_AND_AUDIT_GUIDE.md). Тесты: `task test` = `dotnet test` + `flutter test` (включая 12 golden-тестов `test/goldens/` и стражи `anti_slop_guard_test.dart`, `genres_taxonomy_contract_test.dart`).

## 6. Дизайн-система (Flutter)

Целевая тема — **Steam Deck Dark («Obsidian»)**: строгий графит без синего отлива и неонового шума. Реализация — `ThemeExtension<TsundokuTheme>` + `TsundokuPalette` (`lib/shared/theme/`).

### 6.1. Токены (вместо хардкода hex)

| Токен | Значение | Роль |
|---|---|---|
| `bgCanvas` | `#0D0F14` | Базовый фон |
| `bgSurface` | `#12151C` | Панели, шапка, навигация |
| `bgCard` / `bgElevated` | `#151A26` / `#171B24` | Карточки, модалы |
| `textPrimary` / `textSecondary` / `textMuted` | `#F3F4F6` / `#D1D5DB` / `#9CA3AF` | Иерархия текста весом и яркостью, не радугой |
| `accent` / `accentHover` / `accentSoft` | `#473BB8` / `#3D32A0` / `#A5B4FC` | Фирменный фиолетовый, мягкие подписи |
| `danger` / `success` / `warning` | семантические | Статусы |

Хардкод `Color(0x…)` в виджетах запрещён (страж `inspect_code_smells.dart` подсвечивает дубли литералов) — только токены темы.

### 6.2. Математика интерфейса

1. **Box Math**: внешний `padding` контейнера ≥ внутреннему `gap` между детьми (`padding: 24` → `gap: 8–12`).
2. **Measure**: длинные тексты ограничены по ширине (~65–75ch), строки на весь экран запрещены.
3. **Иерархия**: вес + яркость (`textPrimary` semibold / `textMuted` small), а не разноцветность.

### 6.3. Анимации и производительность

- Никаких «переходов всего» (`transition-all` эпохи CSS) — в Flutter это значит: **целевые** implicit-анимации (`AnimatedContainer`, `AnimatedOpacity`, `AnimatedScale`) с явной кривой (`Curves.easeOutCubic` и родня), а не дефолтный `linear`.
- Микроинтеракции: 150–200 мс; `duration > 600ms` — только кинематографичный зум постера (страж `audit_animations.dart`).
- Масштаб hover карточки — деликатный (≤1.02–1.03), без агрессивных scale-прыжков.
- `AnimationController` — всегда `vsync` + `dispose()`; `AnimatedBuilder` — всегда `child:`; тяжёлые `BackdropFilter`/blur — точечно, не на каждый кадр списка.

### 6.4. Anti-slop (антипаттерны AI-генераторов)

1. Никаких градиентных текстов, неоновых свечений и «крипто-лендинга».
2. Никаких декоративных эмодзи в UI-коде и uppercase-kickers — страж `test/architecture/anti_slop_guard_test.dart` падает на регресс.
3. Семантика: интерактив — на виджетах с семантикой (`TextButton`/`InkWell`/`Semantics`), «кликабельный Container» без роли — slop.
4. Типы медиа не протекают в жанры (следит `anti_slop_guard_test.dart` + таксономия слагов).
