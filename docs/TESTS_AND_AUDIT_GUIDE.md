# 📖 Полное руководство по тестированию, аудиту и оптимизации Tsundoku

> **Актуально для стека:** `.NET 10 NativeAOT` (сервер) + нативный `Flutter Desktop/Mobile` клиент (`tsundoku-flutter/`) + чистые Dart-скрипты (`scripts/*.dart`, только SDK-библиотеки, без Node.js).
>
> **Оркестрация:** [`Taskfile.yml`](../Taskfile.yml) — `task <имя>`; каждый пункт можно запускать и напрямую через `dart run scripts/<имя>.dart`.

## 📑 Оглавление

1. [Архитектурный обзор](#1-архитектурный-обзор)
2. [Главные команды оркестрации](#2-главные-команды-оркестрации)
3. [Сводная таблица Dart-скриптов (`scripts/`)](#3-сводная-таблица-dart-скриптов-scripts)
4. [Статический контур качества](#4-статический-контур-качества)
5. [Тестирование: xUnit + flutter test + Golden](#5-тестирование-xunit--flutter-test--golden)
6. [Бэкенд и База данных (.NET 10 + BenchmarkDotNet + SQLite)](#6-бэкенд-и-база-данных-net-10--benchmarkdotnet--sqlite)
7. [Безопасность и зависимости](#7-безопасность-и-зависимости)
8. [Нагрузочные и memory-испытания](#8-нагрузочные-и-memory-испытания)
9. [AI UI/UX ревью интерфейса (Gemini)](#9-ai-uiux-ревью-интерфейса-gemini)
10. [Правила и бюджеты](#10-правила-и-бюджеты)

---

## 1. Архитектурный обзор

Tsundoku — персональный трекер медиатеки (книги/манга/аниме/ТВ/фильмы/игры) из двух частей:

| Компонент | Технология | Что делает |
| --- | --- | --- |
| `MediaTracker.Server` | .NET 10, **NativeAOT**, ASP.NET Core Minimal API | REST API + SQLite (через `Microsoft.Data.Sqlite`/`e_sqlite3`), импорт офлайн-баз, внешний поиск/обложки, трей и лаунчер на десктопе |
| `tsundoku-flutter/` | Flutter Desktop (Windows/Linux) + Android | Нативный клиент: подключается к серверу по HTTP (`connections.json`), мульти-подключение к нескольким серверам |
| `MediaTracker.Tests` | xUnit + coverlet | Модульные и интеграционные тесты бэкенда (47 файлов) |
| `MediaTracker.Benchmarks` | BenchmarkDotNet | Микробенчмарки горячих методов + сеялер стресс-БД |
| `MediaTracker.Generators` | Source generators | Кодогенерация на этапе сборки |
| `scripts/` | Dart (SDK-only) | Весь аудиторно-инструментальный контур: 18 скриптов + `sqlite_ffi.dart` |

Ключевые продукты уровня приложения:

- **`settings.jsonc`** — единый конфиг клиента (все выборки UI привязаны к нему; схема — `settings.schema.json`);
- **`connections.json`** — список подключений клиента к серверам (мульти-подключение);
- **локализация `slang`** — типизированные namespaces в `tsundoku-flutter/lib/i18n/en/` и `ru/`, кодогенерация `dart run slang`;
- **`GenreResolver`** — Zero-Allocation разрешение жанров по каноническим латинским слагам из `MediaTracker.Server/Resources/genres-dictionary.json`; контракт локализации защищён тестом `genres_taxonomy_contract_test.dart`.

## 2. Главные команды оркестрации

| Команда | Что делает |
| --- | --- |
| `task fix` | `dart format` (lib/test/scripts) + `dart run slang` + code smells с автофиксом + `dotnet format` |
| `task check` | То же в режиме проверки без изменений (`dart format --set-exit-if-changed`, `flutter analyze`, smells, `dotnet format --verify-no-changes`) |
| `task test` | Все тесты: `dotnet test` + `flutter test` |
| `task build` | `bash ./build.sh` — единый конвейер сборки (Flutter UI → openapi.json → NativeAOT → `dist/Tsundoku-Portable`, на Linux ещё AppImage) |
| `task seed` | Пересоздать богатую dev-БД (`data-dev/tracker.db`) |
| `task screenshots` | Все 31 полноразмерных скриншота UI в `docs/images/` |
| `task audit` | Полный комбайн аудита → `docs/AUDIT_REPORT.md` + `docs/AUDIT_REPORT.html` |
| `task bench` | BenchmarkDotNet + замер памяти сервера |

Незаменимые точечные таски: `task i18n` (slang-кодогенерация), `task security`, `task openapi`, `task coverage`, `task smoke`, `task visual`, `task visual:approve` (golden-эталоны), `task genres:extract`.

## 3. Сводная таблица Dart-скриптов (`scripts/`)

Все скрипты запускаются так: `dart run scripts/<имя>.dart [флаги]`. Никаких зависимостей: только `dart:io` / `dart:convert` / `dart:math` / `dart:ffi`.

| Скрипт | Назначение | Артефакты |
| --- | --- | --- |
| `audit_runner.dart` | Оркестратор аудита: `fix / test / security / audit / visual / visual:approve / report`, SHA-256 кэш C#-бенчей | `reports/.cache-manifest.json` |
| `generate_audit_report.dart` | Сводный отчёт (Markdown + HTML-дашборд, собственный GFM-рендерер) | `docs/AUDIT_REPORT.md`, `docs/AUDIT_REPORT.html` |
| `seed_dev_db.dart` | Богатая детерминированная dev-БД: канонические слаги жанров, Noragami-фикстуры, история, NeedsReview | `data-dev/tracker.db` |
| `capture_docs_screenshots.dart` | Поднимает сервер на seeded БД и гоняет Flutter screenshot-runner | `docs/images/*.png` (31 шт.) |
| `inspect_code_smells.dart` | Микрооптимизации C# (EF/LINQ/Span) + Dart/Flutter (`--fix` для автофикса) | `reports/code-smells.json` |
| `audit_animations.dart` | Аудит анимаций Flutter-виджетов (контроллеры, кривые, blur-цена, dispose) | `reports/animation-audit.json`, `tsundoku-flutter/ANIMATION_AUDIT.md` |
| `security_audit.dart` | NuGet CVE + `flutter pub outdated` + скан секретов | `reports/security-audit.json` |
| `inspect_sqlite_health.dart` | PRAGMA integrity/freelist/checkpoint через `sqlite_ffi.dart` | `reports/sqlite-health.json` |
| `extract_offline_genres.dart` | Сверка тегов офлайн-баз со словарём жанров (read-only) | консоль |
| `measure_api_payloads.dart` | Raw/Gzip/Brotli размеры + латентность эндпоинтов против бюджетов | `reports/api-payloads.json` |
| `measure_memory.dart` | RSS/GC-heap сервера: cold idle → stress → trim-memory | `reports/memory-benchmark.json` |
| `run_benchmarks.dart` | BenchmarkDotNet (Release, ShortRunJob) + проверка бюджетов | `reports/benchmarks-summary.json` |
| `profile_backend.dart` | Макропрофилирование: EventPipe → SpeedScope + counters, Top-10 методов | `reports/backend-profile-summary.json` |
| `stress_test.dart` | Нагрузочный тест API (`--count=<N>`, пул обложек, UX-вердикт) | `reports/stress/result-*.json` |
| `parse_backend_coverage.dart` | Разбор Cobertura XML (coverlet), фильтр NuGet-шума | `reports/backend-coverage.json` |
| `parse_frontend_coverage.dart` | Разбор `tsundoku-flutter/coverage/lcov.info` | `reports/frontend-coverage.json` |
| `smoke_test_artifact.dart` | Smoke собранного артефакта: boot, API, UI-бандл, лог, graceful shutdown | exit code |
| `ai_ui_review.dart` | Gemini-ревью скриншотов (нужен `GEMINI_API_KEY`) | `reports/ai-ui-review.json` |
| `sqlite_ffi.dart` | Общая библиотека: SQLite через `dart:ffi` + `e_sqlite3.dll` проекта | — |

Порты для временных серверов, чтобы не конфликтовать: `5199` (screenshots), `5198` (payloads/seed), `5197` (ai-review), `5055` (smoke).

## 4. Статический контур качества

```bash
task check          # всё сразу
# или по отдельности:
dart format --output=none --set-exit-if-changed tsundoku-flutter/lib tsundoku-flutter/test scripts
cd tsundoku-flutter && flutter analyze
dotnet format --verify-no-changes
dart run scripts/inspect_code_smells.dart
```

- **`flutter analyze`** — линтер Flutter (0 допущенных замечаний в CI-базе).
- **`inspect_code_smells.dart`** — инспектор микрооптимизаций: C# (`EF-NoTracking`, `LINQ-Optimizations`, `Generated-Regex`, `Span-Allocations`) и Dart (`Flutter-Duplicate-Style`, `Dart-Uncached-Regex`, `Dart-Magic-Numbers`, `Dart-Nested-Ternary`, `Heavy-Event-Debounce`). Флаг `--fix` безопасно исправляет C#-правила в файле.
- **`audit_animations.dart`** — статический аудит анимаций: контроллеры без `dispose`, `vsync`, неявные `Animated*` без `curve`, `BackdropFilter`-цена, анимации внутри `build()`.
- **`anti_slop_guard_test.dart`** (`tsundoku-flutter/test/architecture/`) — архитектурный анти-slop страж, выполняется на каждом `flutter test`: запрещает декоративные эмодзи в коде UI, uppercase-kickers, material-`labelText`/тавтологический `hintText`, протекание типов медиа в жанры.

## 5. Тестирование: xUnit + flutter test + Golden

### 5.1. C# — xUnit + coverlet (`MediaTracker.Tests`, 47 файлов)

```bash
dotnet test MediaTracker.Tests/MediaTracker.Tests.csproj
# с покрытием:
task coverage   # coverlet → reports/coverage → parse_backend_coverage.dart
```

Парсер покрытия фильтрует NuGet/framework-источники (`/_1/…`) — метрика считается только по продуктовым сборкам `Tsundoku*`.

### 5.2. Dart — flutter test (≈201 тестовых файла)

```bash
cd tsundoku-flutter
flutter test
# с покрытием:
flutter test --coverage   # → coverage/lcov.info → task coverage доворачивает до reports/
```

Слои тестов: `test/entities/` (модели), `test/shared/` (ui/utils/api/i18n), `test/widgets/` (карточки, детальная, статы), `test/features/` (флоу), `test/views/`, `test/app/`.

Специальные контуры:

- **Golden-тесты** — `test/goldens/*_golden_test.dart` (12 файлов). Загрузка шрифтов Inter/lucide и локали `ru` идёт автоматически через `test/flutter_test_config.dart` + `golden_matrix` (матричная сборка эталонов). Утверждение новых эталонов:
  ```bash
  cd tsundoku-flutter && flutter test --update-goldens test/goldens
  # или: task visual:approve
  ```
- **`anti_slop_guard_test.dart`** — см. раздел 4; правится не удалением теста, а устранением slop в `lib/`.
- **`genres_taxonomy_contract_test.dart`** (`test/shared/i18n/`) — контракт: канонические латинские слаги жанров сервера полностью покрыты локализацией `genres`-namespace (`en`/`ru`). Новый жанр в `genres-dictionary.json` без перевода красит тест.
- **`test/screenshots/docs_screenshots_test.dart`** — рендер всех 31 экранов против живого сервера; запускается оркестратором `capture_docs_screenshots.dart` (env `TSUNDOKU_SCREENSHOT_BASE_URL` / `TSUNDOKU_SCREENSHOT_OUT_DIR`).

## 6. Бэкенд и База данных (.NET 10 + BenchmarkDotNet + SQLite)

| Контур | Команда | Отчёт |
| --- | --- | --- |
| Микробенчмарки | `task bench` / `dart run scripts/run_benchmarks.dart [--skip-run]` | `reports/benchmarks-summary.json` |
| Макропрофиль под нагрузкой | `dart run scripts/profile_backend.dart [--gcdump]` | `reports/backend-profile-summary.json`, `reports/trace/` |
| Замер памяти (RSS/heap) | `dart run scripts/measure_memory.dart [--keep]` | `reports/memory-benchmark.json` |
| Сетевые бюджеты API | `dart run scripts/measure_api_payloads.dart` | `reports/api-payloads.json` |
| Здоровье SQLite | `dart run scripts/inspect_sqlite_health.dart [dbPath]` | `reports/sqlite-health.json` |

Бюджеты микробенчей заданы в `run_benchmarks.dart` (`BUDGETS`): `EvaluateCandidates` ≤ 200 мкс, `NormalizeGenres` ≤ 50 мкс и т.д. Превышение — warnings-режим (не роняет пайплайн, но попадает в отчёт).

SQLite-здоровье: `integrity_check` = `ok`, фрагментация ≤ 15%, freelist ≤ 100 страниц; скрипт открывает базу read-only и не пишет в неё (в т.ч. защищённые офлайн-базы из `Databases/`).

## 7. Безопасность и зависимости

```bash
task security   # или: dart run scripts/security_audit.dart
```

Три контура в одном отчёте `reports/security-audit.json`:

1. **NuGet** — `dotnet list package --vulnerable --include-transitive` (учёт подавлений);
2. **Flutter pub** — `flutter pub outdated`: дрейф версий, discontinued-пакеты (CVE-фидов у pub нет — дрейф информационный);
3. **Секреты** — регулярный скан 6 паттернов (Stripe/AWS/GitHub/Slack/Google/RSA-ключи) по `MediaTracker.*`, `tsundoku-flutter/lib|test`, `scripts` (847+ файлов).

## 8. Нагрузочные и memory-испытания

```bash
task stress                                      # стресс-тест на 25 000 элементов
dart run scripts/stress_test.dart --count=500    # быстрый прогон
dart run scripts/stress_test.dart --count=25000  # базовый
```

Стресс-тест: одноразовая БД через `MediaTracker.Benchmarks --seed-db` (с процедурным пулом обложек), сервер в Production-режиме, латентность API (list/search/stats/pagination), UI-путь на уровне API (пачки виртуального скролла + обложки), итог `uxVerdict` + SQLite integrity. Отчёты: `reports/stress/result-<count>.json`.

## 9. AI UI/UX ревью интерфейса (Gemini)

```bash
# нужен GEMINI_API_KEY в окружении или в корневом .env
task ai-review   # или: dart run scripts/ai_ui_review.dart
```

Пайплайн: сервер на seeded dev-БД → Flutter screenshot-runner → скриншоты сжимаются чистым Dart PNG-кодеком (≤1280px) → Gemini REST API (выбор flash-модели автоматически) → `reports/ai-ui-review.json` → регенерация аудита. Прокси берётся из `HTTPS_PROXY`/`HTTP_PROXY` (в т.ч. из `.env`).

## 10. Правила и бюджеты

| Параметр | Источник | Порог |
| --- | --- | --- |
| Gzip `/api/media` (500 items) | `measure_api_payloads.dart` | ≤ 60 KB |
| Средняя латентность API | там же | ≤ 100 ms |
| Фрагментация SQLite | `inspect_sqlite_health.dart` | ≤ 15%, freelist ≤ 100 |
| Бюджеты бенчей | `run_benchmarks.dart` (`BUDGETS`) | per-method наносекунды/байты |
| Сводный вердикт | `generate_audit_report.dart` | `docs/AUDIT_REPORT.{md,html}` |
| Сплошной pipeline | `task audit` / `dart run scripts/audit_runner.dart` | SHA-256 кэш C# для бенчей/профиля |
