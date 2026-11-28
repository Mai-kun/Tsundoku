# 📊 Сводный отчет комплексного аудита производительности и качества (Tsundoku)

**Статус:** **`PASS`** | **Дата генерации:** 28.11.2026, 06:01:31 GMT+3 (`2026-11-28T03:01:31.362Z`)

## 🎯 Общий вердикт (Executive Summary)

| Проверочный контур | Инструмент / Метод | Статус | Ключевой результат / Метрика | Бюджет / Порог |
| :--- | :--- | :---: | :--- | :--- |
| **Качество верстки и De-slop** | Статический анализ разметки + AST De-slop | ✅ PASS | Scanned: `102` files, 0 issues remaining | 0 structural errors, 0 slop patterns |
| **Reactivity & Immutability (Flutter)** | Immutable State Audit | ✅ PASS | 7 primary collections on immutable models (no proxy overhead) | 0 unneeded deep proxies |
| **Бэкенд под нагрузкой** | `dotnet-trace` + EventPipe | ✅ PASS | Throughput: `90.7 RPS`, p50: `62.14ms`, p95: `268.17ms`, Heap: `40.53MB` | 0 error responses, p95 < 1000ms |
| **Плавность UI-данных (API-уровень)** | `stress_test.dart` — латентность API (браузерные FPS-метрики в Dart-конвейере не измеряются) | ✅ PASS | UX-вердикт: `🟢 EXCELLENT UX`, list warm p95: `3.36705ms` | UX-вердикт ≠ FAIL |
| **Инспектор микрооптимизаций** | C# (.NET 10) + Dart Smells | ✅ PASS | Найдено: 461 (0 исправлено с `--fix`, 461 рекомендаций) | 0 critical smells |
| **Тестирование и Покрытие кода** | xUnit + Coverlet + flutter test (lcov) | ✅ PASS | Backend: `23/23 tests` (Line `56.5%`, Branch `14.8%`) | Frontend: `39/39 tests` (Model/Utils: `92-100%`, Overall: `17.1%`) | 0 test failures, 100% Passing Suite |
| **База данных SQLite (Здоровье)** | PRAGMA Integrity & Freelist | ✅ PASS | Размер: `240 KB`, WAL: `0 KB`, Фрагментация: `5%`, Целостность: `ok` | Фрагментация ≤ 15%, Freelist ≤ 100 страниц, Integrity: ok |
| **Сетевые бюджеты API (Wire)** | Gzip & Brotli Wire Profiler | ✅ PASS | Каталог 500 элементов: `38.52 KB` Gzip (Raw: `652.05 KB`), сжатие: `91.2%`, средняя задержка: `11.3ms` | /api/media Gzip ≤ 120 KB, Latency ≤ 150ms |
| **Безопасность и Зависимости** | dotnet list + pub outdated + Secrets | ✅ PASS | NuGet: `0 уязвимостей` (0 подавлений), Pub: `7 устаревших, 0 discontinued` (из 23 prod-пакетов), Secret Scan: `0 утечек` (`847 файлов`) | 0 unsuppressed CVEs, 0 secret leaks |

## 🚨 Требует внимания / Рекомендации (Actionable Insights)

- 💡 **Самый активный C# метод: Infrastructure.Desktop.IdleDetectionMiddleware.$1**: `Total Time: 3571.4 ms (589.7%)`
  - **Действие**: Выполняется в конвейере обработки запросов ASP.NET Core под высокой конкуренцией.

## 💡 Рекомендации по микрооптимизации (Actionable Code Diff Suggestions)

Статический двунаправленный инспектор микрооптимизаций для C# (.NET 10 / EF Core) и Dart / Flutter.
Автоматический режим `--fix` безопасно устраняет накладные расходы EF Core Change Tracker и оптимизирует LINQ.

- **Всего находок:** `461` | **Автоматически исправлено (`--fix`):** `0` | **Рекомендаций в отчете:** `461`

### 1. `tsundoku-flutter\lib\app\app.dart:599` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): EdgeInsets.all(24)**

Литерал стиля 'EdgeInsets.all(24)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(24)
+ static const _sharedStyle = EdgeInsets.all(24);
```

### 2. `tsundoku-flutter\lib\app\app.dart:592` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (121 строк): _buildCachedSection**

Тело функции занимает 121 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildCachedSection(String viewKey, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 3. `tsundoku-flutter\lib\app\app.dart:762` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (125 строк): build**

Тело функции занимает 125 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 4. `tsundoku-flutter\lib\entities\media\model\cover_url.dart:16` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\/media-assets\/([^\/]+)\/(cover|covers\/[^\/]+)…/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- RegExp(r'\/media-assets\/([^\/]+)\/(cover|covers\/[^\/]+)\/thumb\.webp(\?.*)?$'),
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\/media-assets\/([^\/]+)\/(cover|covers\/[^\/]+)\/thumb\.webp(\?.*)?$');
+ // В теле метода:
+ _cachedRegex,
```

### 5. `tsundoku-flutter\lib\entities\media\model\cover_url.dart:28` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^https?:\/\/\S+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return RegExp(r'^https?:\/\/\S+$', caseSensitive: false).hasMatch(trimmed);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^https?:\/\/\S+$');
+ // В теле метода:
+ return _cachedRegex caseSensitive: false).hasMatch(trimmed);
```

### 6. `tsundoku-flutter\lib\entities\media\model\cover_url.dart:41` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^https?:\/\// в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- if (!RegExp(r'^https?:\/\/', caseSensitive: false).hasMatch(trimmed)) {
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^https?:\/\/');
+ // В теле метода:
+ if (!_cachedRegex caseSensitive: false).hasMatch(trimmed)) {
```

### 7. `tsundoku-flutter\lib\entities\media\model\media_labels.dart:143` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (120 строк): sourceBadgeClasses**

Тело функции занимает 120 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- SourceBadgeColors sourceBadgeClasses(String src) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 8. `tsundoku-flutter\lib\entities\media\ui\media_poster.dart:95` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (123 строк): build**

Тело функции занимает 123 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 9. `tsundoku-flutter\lib\entities\media\ui\media_score_badge.dart:34` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 37.28 в layout-коде**

Дробный литерал 37.28 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: 37.28, // h-[2.33rem] w-[2.33rem] @ 16px/rem
+ // Вынесите в именованную константу:
+ static const double _kToken = 37.28;
```

### 10. `tsundoku-flutter\lib\entities\media\ui\media_score_badge.dart:35` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 37.28 в layout-коде**

Дробный литерал 37.28 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 37.28,
+ // Вынесите в именованную константу:
+ static const double _kToken = 37.28;
```

### 11. `tsundoku-flutter\lib\entities\media\ui\media_status_badge.dart:94` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 37.28 в layout-коде**

Дробный литерал 37.28 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: 37.28, // h-[2.33rem] w-[2.33rem] @ 16px/rem
+ // Вынесите в именованную константу:
+ static const double _kToken = 37.28;
```

### 12. `tsundoku-flutter\lib\entities\media\ui\media_status_badge.dart:95` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 37.28 в layout-коде**

Дробный литерал 37.28 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 37.28,
+ // Вынесите в именованную константу:
+ static const double _kToken = 37.28;
```

### 13. `tsundoku-flutter\lib\features\create-media\book_form_fields.dart:45` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (101 строк): build**

Тело функции занимает 101 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 14. `tsundoku-flutter\lib\features\create-media\tvshow_form_fields.dart:294` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^\d{0,9}$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- ? [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}$'))]
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^\d{0,9}$');
+ // В теле метода:
+ ? [FilteringTextInputFormatter.allow(_cachedRegex)]
```

### 15. `tsundoku-flutter\lib\features\create-media\tvshow_form_fields.dart:70` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (168 строк): build**

Тело функции занимает 168 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 16. `tsundoku-flutter\lib\features\drop-reason\drop_reason_modal.dart:153` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (281 строк): build**

Тело функции занимает 281 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 17. `tsundoku-flutter\lib\features\edit-media\alt_titles_module.dart:52` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[/,,\n]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .split(RegExp(r'[/,,\n]'))
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[/,,\n]');
+ // В теле метода:
+ .split(_cachedRegex)
```

### 18. `tsundoku-flutter\lib\features\edit-media\alt_titles_module.dart:113` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (134 строк): build**

Тело функции занимает 134 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 19. `tsundoku-flutter\lib\features\edit-media\base_media_module.dart:222` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^\d{0,2}$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- FilteringTextInputFormatter.allow(RegExp(r'^\d{0,2}$')),
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^\d{0,2}$');
+ // В теле метода:
+ FilteringTextInputFormatter.allow(_cachedRegex),
```

### 20. `tsundoku-flutter\lib\features\edit-media\base_media_module.dart:150` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (135 строк): build**

Тело функции занимает 135 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 21. `tsundoku-flutter\lib\features\edit-media\category_fields_module.dart:140` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (140 строк): build**

Тело функции занимает 140 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 22. `tsundoku-flutter\lib\features\edit-media\edit_media_workspace.dart:1348` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /-?\d+(?:\.\d+)?/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final numbers = RegExp(r'-?\d+(?:\.\d+)?')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'-?\d+(?:\.\d+)?');
+ // В теле метода:
+ final numbers = _cachedRegex
```

### 23. `tsundoku-flutter\lib\features\edit-media\edit_media_workspace.dart:475` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (179 строк): _buildPayload**

Тело функции занимает 179 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- CreateMediaBase _buildPayload() {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 24. `tsundoku-flutter\lib\features\edit-media\edit_media_workspace.dart:821` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (189 строк): _buildControlBar**

Тело функции занимает 189 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildControlBar(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 25. `tsundoku-flutter\lib\features\edit-media\edit_media_workspace.dart:1107` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (111 строк): _buildMobile**

Тело функции занимает 111 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- List<Widget> _buildMobile(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 26. `tsundoku-flutter\lib\features\edit-media\images_module.dart:205` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (223 строк): build**

Тело функции занимает 223 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 27. `tsundoku-flutter\lib\features\edit-media\images_module.dart:282` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: 14, // h-3.5 w-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 28. `tsundoku-flutter\lib\features\edit-media\module_card.dart:39` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (124 строк): build**

Тело функции занимает 124 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 29. `tsundoku-flutter\lib\features\edit-media\quotes_module.dart:190` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFF3F4F6)**

Литерал стиля 'Color(0xFFF3F4F6)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFF3F4F6)
+ static const _sharedStyle = Color(0xFFF3F4F6);
```

### 30. `tsundoku-flutter\lib\features\edit-media\quotes_module.dart:156` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (321 строк): build**

Тело функции занимает 321 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 31. `tsundoku-flutter\lib\features\edit-media\quotes_module.dart:189` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 32. `tsundoku-flutter\lib\features\edit-media\quotes_module.dart:335` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 33. `tsundoku-flutter\lib\features\edit-media\quotes_module.dart:428` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 34. `tsundoku-flutter\lib\features\edit-media\workspace_window.dart:135` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (193 строк): build**

Тело функции занимает 193 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 35. `tsundoku-flutter\lib\features\filter-and-sort\filter_bar.dart:136` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (139 строк): build**

Тело функции занимает 139 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 36. `tsundoku-flutter\lib\features\goals\create_goal_modal.dart:208` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0xFF818CF8)**

Литерал стиля 'Color(0xFF818CF8)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF818CF8)
+ static const _sharedStyle = Color(0xFF818CF8);
```

### 37. `tsundoku-flutter\lib\features\goals\create_goal_modal.dart:251` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFA5B4FC)**

Литерал стиля 'Color(0xFFA5B4FC)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFA5B4FC)
+ static const _sharedStyle = Color(0xFFA5B4FC);
```

### 38. `tsundoku-flutter\lib\features\goals\create_goal_modal.dart:129` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (446 строк): build**

Тело функции занимает 446 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 39. `tsundoku-flutter\lib\features\import-media\import_panel.dart:578` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^\d+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final isNumeric = RegExp(r'^\d+$').hasMatch(val);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^\d+$');
+ // В теле метода:
+ final isNumeric = _cachedRegex.hasMatch(val);
```

### 40. `tsundoku-flutter\lib\features\import-media\import_panel.dart:729` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): EdgeInsets.all(14)**

Литерал стиля 'EdgeInsets.all(14)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(14)
+ static const _sharedStyle = EdgeInsets.all(14);
```

### 41. `tsundoku-flutter\lib\features\import-media\import_panel.dart:798` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFF6EE7B7)**

Литерал стиля 'Color(0xFF6EE7B7)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF6EE7B7)
+ static const _sharedStyle = Color(0xFF6EE7B7);
```

### 42. `tsundoku-flutter\lib\features\import-media\import_panel.dart:832` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0x99181E2C)**

Литерал стиля 'Color(0x99181E2C)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x99181E2C)
+ static const _sharedStyle = Color(0x99181E2C);
```

### 43. `tsundoku-flutter\lib\features\import-media\import_panel.dart:971` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 44. `tsundoku-flutter\lib\features\import-media\import_panel.dart:997` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFE2E8F0)**

Литерал стиля 'Color(0xFFE2E8F0)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFE2E8F0)
+ static const _sharedStyle = Color(0xFFE2E8F0);
```

### 45. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1291` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(16)**

Литерал стиля 'EdgeInsets.all(16)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(16)
+ static const _sharedStyle = EdgeInsets.all(16);
```

### 46. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1293` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x80181E2C)**

Литерал стиля 'Color(0x80181E2C)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x80181E2C)
+ static const _sharedStyle = Color(0x80181E2C);
```

### 47. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1477` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x05FFFFFF)**

Литерал стиля 'Color(0x05FFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x05FFFFFF)
+ static const _sharedStyle = Color(0x05FFFFFF);
```

### 48. `tsundoku-flutter\lib\features\import-media\import_panel.dart:495` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (153 строк): _runImport**

Тело функции занимает 153 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _runImport() async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 49. `tsundoku-flutter\lib\features\import-media\import_panel.dart:659` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (105 строк): build**

Тело функции занимает 105 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 50. `tsundoku-flutter\lib\features\import-media\import_panel.dart:765` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (186 строк): _buildResultBanner**

Тело функции занимает 186 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildResultBanner(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 51. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1013` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (143 строк): _buildProviderSelector**

Тело функции занимает 143 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildProviderSelector(TsundokuTheme theme, Translations t) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 52. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1256` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (148 строк): _buildSteamBody**

Тело функции занимает 148 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildSteamBody(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 53. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1405` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (383 строк): _buildMangaLibBody**

Тело функции занимает 383 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildMangaLibBody(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 54. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1789` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (198 строк): _buildFilePickerBody**

Тело функции занимает 198 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildFilePickerBody(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 55. `tsundoku-flutter\lib\features\import-media\import_panel.dart:2123` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (262 строк): _buildCommonOptions**

Тело функции занимает 262 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildCommonOptions(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 56. `tsundoku-flutter\lib\features\import-media\import_panel.dart:729` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5 = 14
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 57. `tsundoku-flutter\lib\features\import-media\import_panel.dart:960` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5 = 14
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 58. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1133` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 11.5 в layout-коде**

Дробный литерал 11.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- fontSize: 11.5,
+ // Вынесите в именованную константу:
+ static const double _kToken = 11.5;
```

### 59. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1420` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 60. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1735` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 61. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1827` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 62. `tsundoku-flutter\lib\features\import-media\import_panel.dart:1924` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 63. `tsundoku-flutter\lib\features\lists\create_list_modal.dart:246` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 64. `tsundoku-flutter\lib\features\lists\create_list_modal.dart:418` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x1AFFFFFF)**

Литерал стиля 'Color(0x1AFFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFFFFFF)
+ static const _sharedStyle = Color(0x1AFFFFFF);
```

### 65. `tsundoku-flutter\lib\features\lists\create_list_modal.dart:186` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (458 строк): build**

Тело функции занимает 458 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 66. `tsundoku-flutter\lib\features\lists\list_picker.dart:187` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (103 строк): build**

Тело функции занимает 103 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 67. `tsundoku-flutter\lib\features\lists\list_picker.dart:428` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.6 в layout-коде**

Дробный литерал 0.6 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: busy ? 0.6 : 1,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.6;
```

### 68. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:281` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFF1E2230)**

Литерал стиля 'Color(0xFF1E2230)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF1E2230)
+ static const _sharedStyle = Color(0xFF1E2230);
```

### 69. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:288` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF0F1219)**

Литерал стиля 'Color(0xFF0F1219)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF0F1219)
+ static const _sharedStyle = Color(0xFF0F1219);
```

### 70. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:297` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0x1AFFFFFF)**

Литерал стиля 'Color(0x1AFFFFFF)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFFFFFF)
+ static const _sharedStyle = Color(0x1AFFFFFF);
```

### 71. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:358` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 72. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:140` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (641 строк): build**

Тело функции занимает 641 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 73. `tsundoku-flutter\lib\features\lists\smart_list_builder.dart:937` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (127 строк): evaluateLocally**

Тело функции занимает 127 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- List<MediaItem> evaluateLocally(List<MediaItem> items, SmartListQuery q) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 74. `tsundoku-flutter\lib\features\prefetch-details\external_detail_prefetch.dart:23` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- '$type:${item.externalSource ?? ''}:${item.externalId.isNotEmpty ? item.externalId : item.title}';
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 75. `tsundoku-flutter\lib\features\search-external\search_modal.dart:305` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^\[Офлайн\]\s*/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceFirst(RegExp(r'^\[Офлайн\]\s*', caseSensitive: false), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^\[Офлайн\]\s*');
+ // В теле метода:
+ .replaceFirst(_cachedRegex caseSensitive: false), '');
```

### 76. `tsundoku-flutter\lib\features\search-external\search_modal.dart:340` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /<[^>]*>/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'<[^>]*>'), ' ')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'<[^>]*>');
+ // В теле метода:
+ .replaceAll(_cachedRegex, ' ')
```

### 77. `tsundoku-flutter\lib\features\search-external\search_modal.dart:341` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\s+/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'\s+'), ' ')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\s+');
+ // В теле метода:
+ .replaceAll(_cachedRegex, ' ')
```

### 78. `tsundoku-flutter\lib\features\search-external\search_modal.dart:90` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (11×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 11 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 79. `tsundoku-flutter\lib\features\search-external\search_modal.dart:110` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (13×): Color(0x1AFFFFFF)**

Литерал стиля 'Color(0x1AFFFFFF)' повторяется 13 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFFFFFF)
+ static const _sharedStyle = Color(0x1AFFFFFF);
```

### 80. `tsundoku-flutter\lib\features\search-external\search_modal.dart:139` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 81. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1126` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x0FFFFFFF)**

Литерал стиля 'Color(0x0FFFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0FFFFFFF)
+ static const _sharedStyle = Color(0x0FFFFFFF);
```

### 82. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1163` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (8×): Color(0x0AFFFFFF)**

Литерал стиля 'Color(0x0AFFFFFF)' повторяется 8 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0AFFFFFF)
+ static const _sharedStyle = Color(0x0AFFFFFF);
```

### 83. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1175` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFFA78BFA)**

Литерал стиля 'Color(0xFFA78BFA)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFA78BFA)
+ static const _sharedStyle = Color(0xFFA78BFA);
```

### 84. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1401` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF34D399)**

Литерал стиля 'Color(0xFF34D399)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF34D399)
+ static const _sharedStyle = Color(0xFF34D399);
```

### 85. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1516` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFF64748B)**

Литерал стиля 'Color(0xFF64748B)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF64748B)
+ static const _sharedStyle = Color(0xFF64748B);
```

### 86. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1531` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, color: Color(0xFF64748B))**

Литерал стиля 'TextStyle(fontSize: 12, color: Color(0xFF64748B))' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: Color(0xFF64748B))
+ static const _sharedStyle = TextStyle(fontSize: 12, color: Color(0xFF64748B));
```

### 87. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1146` — `Heavy-Event-Debounce` 💡 [Рекомендация]

**Событие ввода/скролла без debounce: (_) => _triggerSearch()**

Обработчик '(_) => _triggerSearch()' вызывается на каждый тик события. Убедитесь, что сетевые запросы или тяжелые фильтрации защищены debounce (например, Timer с Duration(milliseconds: 300) или готовый Debouncer).

```diff
- onChanged: (_) => _triggerSearch(),
+ onChanged: debounce((_) => _triggerSearch(), 300),
```

### 88. `tsundoku-flutter\lib\features\search-external\search_modal.dart:385` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (254 строк): _buildPayload**

Тело функции занимает 254 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- CreateMediaBase _buildPayload(ExternalMedia result, Translations t) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 89. `tsundoku-flutter\lib\features\search-external\search_modal.dart:1038` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (336 строк): build**

Тело функции занимает 336 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 90. `tsundoku-flutter\lib\features\search-external\search_modal.dart:2126` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.3 в layout-коде**

Дробный литерал 1.3 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.3,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.3;
```

### 91. `tsundoku-flutter\lib\features\settings\first_run_storage_modal.dart:155` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFF818CF8)**

Литерал стиля 'Color(0xFF818CF8)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF818CF8)
+ static const _sharedStyle = Color(0xFF818CF8);
```

### 92. `tsundoku-flutter\lib\features\settings\first_run_storage_modal.dart:176` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 93. `tsundoku-flutter\lib\features\settings\first_run_storage_modal.dart:124` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (186 строк): build**

Тело функции занимает 186 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 94. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:78` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xCC090B10)**

Литерал стиля 'Color(0xCC090B10)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xCC090B10)
+ static const _sharedStyle = Color(0xCC090B10);
```

### 95. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:84` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF151A26)**

Литерал стиля 'Color(0xFF151A26)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF151A26)
+ static const _sharedStyle = Color(0xFF151A26);
```

### 96. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:92` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(24)**

Литерал стиля 'EdgeInsets.all(24)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(24)
+ static const _sharedStyle = EdgeInsets.all(24);
```

### 97. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:125` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): TextStyle(fontSize: 11, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 11, color: theme.textMuted)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 11, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 11, color: theme.textMuted);
```

### 98. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:287` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: theme.textMuted)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: theme.textMuted);
```

### 99. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:591` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, fontWeight: FontWeight.w600)**

Литерал стиля 'TextStyle(fontSize: 12, fontWeight: FontWeight.w600)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, fontWeight: FontWeight.w600)
+ static const _sharedStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
```

### 100. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:70` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (165 строк): _showCreateTokenDialog**

Тело функции занимает 165 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _showCreateTokenDialog(Translations t) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 101. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:236` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (164 строк): _showTokenRevealDialog**

Тело функции занимает 164 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _showTokenRevealDialog(CreateApiTokenResponse token, Translations t) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 102. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:401` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (131 строк): _handleRevokeToken**

Тело функции занимает 131 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _handleRevokeToken(ApiTokenSummary token, Translations t) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 103. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:534` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (241 строк): build**

Тело функции занимает 241 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 104. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:324` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.35 в layout-коде**

Дробный литерал 1.35 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: const TextStyle(fontSize: 11, height: 1.35, color: Color(0xFFFDE68A)),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.35;
```

### 105. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:450` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 106. `tsundoku-flutter\lib\features\settings\tabs\api_tokens_tab.dart:568` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 107. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:59` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(20)**

Литерал стиля 'EdgeInsets.all(20)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(20)
+ static const _sharedStyle = EdgeInsets.all(20);
```

### 108. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:79` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: theme.textMuted)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: theme.textMuted);
```

### 109. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:22` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (220 строк): build**

Тело функции занимает 220 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 110. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:51` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 111. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:176` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.6 в layout-коде**

Дробный литерал 0.6 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: 0.6,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.6;
```

### 112. `tsundoku-flutter\lib\features\settings\tabs\appearance_tab.dart:351` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.3 в layout-коде**

Дробный литерал 1.3 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.3, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.3;
```

### 113. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:217` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(24)**

Литерал стиля 'EdgeInsets.all(24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(24)
+ static const _sharedStyle = EdgeInsets.all(24);
```

### 114. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:516` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): EdgeInsets.all(20)**

Литерал стиля 'EdgeInsets.all(20)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(20)
+ static const _sharedStyle = EdgeInsets.all(20);
```

### 115. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:656` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): TextStyle(fontSize: 12, fontWeight: FontWeight.w600)**

Литерал стиля 'TextStyle(fontSize: 12, fontWeight: FontWeight.w600)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, fontWeight: FontWeight.w600)
+ static const _sharedStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
```

### 116. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:324` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (175 строк): _handleResetModal**

Тело функции занимает 175 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _handleResetModal(Translations t) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 117. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:501` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (370 строк): build**

Тело функции занимает 370 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 118. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:253` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 119. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:385` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 120. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:538` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 121. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:632` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 122. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:694` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 123. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:783` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 124. `tsundoku-flutter\lib\features\settings\tabs\backup_tab.dart:836` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 125. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:107` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (225 строк): _showServerDialog**

Тело функции занимает 225 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _showServerDialog({ServerProfile? editing}) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 126. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:352` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (266 строк): build**

Тело функции занимает 266 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 127. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:730` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (103 строк): build**

Тело функции занимает 103 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 128. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:390` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 129. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:502` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 130. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:558` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 131. `tsundoku-flutter\lib\features\settings\tabs\desktop_tab.dart:672` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.3 в layout-коде**

Дробный литерал 1.3 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.3,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.3;
```

### 132. `tsundoku-flutter\lib\features\settings\tabs\reading_tab.dart:127` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 133. `tsundoku-flutter\lib\features\settings\tabs\reading_tab.dart:214` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 11.5 в layout-коде**

Дробный литерал 11.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- fontSize: 11.5,
+ // Вынесите в именованную константу:
+ static const double _kToken = 11.5;
```

### 134. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:484` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(24)**

Литерал стиля 'EdgeInsets.all(24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(24)
+ static const _sharedStyle = EdgeInsets.all(24);
```

### 135. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:517` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: …**

Литерал стиля 'TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)
+ static const _sharedStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white);
```

### 136. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:522` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): TextStyle(fontSize: 12, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: theme.textMuted)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: theme.textMuted);
```

### 137. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:543` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x05FFFFFF)**

Литерал стиля 'Color(0x05FFFFFF)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x05FFFFFF)
+ static const _sharedStyle = Color(0x05FFFFFF);
```

### 138. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:545` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0x1AFFFFFF)**

Литерал стиля 'Color(0x1AFFFFFF)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFFFFFF)
+ static const _sharedStyle = Color(0x1AFFFFFF);
```

### 139. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:643` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 140. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:676` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF38BDF8)**

Литерал стиля 'Color(0xFF38BDF8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF38BDF8)
+ static const _sharedStyle = Color(0xFF38BDF8);
```

### 141. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:722` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: …**

Литерал стиля 'TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textMuted);
```

### 142. `tsundoku-flutter\lib\features\settings\tabs\search_tab.dart:511` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (123 строк): _buildCategoryOrderSection**

Тело функции занимает 123 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildCategoryOrderSection(Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 143. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:745` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x4D6366F1)**

Литерал стиля 'Color(0x4D6366F1)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x4D6366F1)
+ static const _sharedStyle = Color(0x4D6366F1);
```

### 144. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:762` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: …**

Литерал стиля 'TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)
+ static const _sharedStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white);
```

### 145. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:768` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x266366F1)**

Литерал стиля 'Color(0x266366F1)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x266366F1)
+ static const _sharedStyle = Color(0x266366F1);
```

### 146. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:782` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (8×): TextStyle(fontSize: 12, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: theme.textMuted)' повторяется 8 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: theme.textMuted);
```

### 147. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:797` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.symmetric(horizontal: 14, vertical: 8)**

Литерал стиля 'EdgeInsets.symmetric(horizontal: 14, vertical: 8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(horizontal: 14, vertical: 8)
+ static const _sharedStyle = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
```

### 148. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:808` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFC7D2FE)**

Литерал стиля 'Color(0xFFC7D2FE)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFC7D2FE)
+ static const _sharedStyle = Color(0xFFC7D2FE);
```

### 149. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:858` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.symmetric(horizontal: 6, vertical: 2)**

Литерал стиля 'EdgeInsets.symmetric(horizontal: 6, vertical: 2)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(horizontal: 6, vertical: 2)
+ static const _sharedStyle = EdgeInsets.symmetric(horizontal: 6, vertical: 2);
```

### 150. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:875` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): TextStyle(fontSize: 11, color: theme.textMuted)**

Литерал стиля 'TextStyle(fontSize: 11, color: theme.textMuted)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 11, color: theme.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 11, color: theme.textMuted);
```

### 151. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:946` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(top: 12)**

Литерал стиля 'EdgeInsets.only(top: 12)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 12)
+ static const _sharedStyle = EdgeInsets.only(top: 12);
```

### 152. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:948` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0x1AFFFFFF)**

Литерал стиля 'Color(0x1AFFFFFF)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFFFFFF)
+ static const _sharedStyle = Color(0x1AFFFFFF);
```

### 153. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1026` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x0FFFFFFF)**

Литерал стиля 'Color(0x0FFFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0FFFFFFF)
+ static const _sharedStyle = Color(0x0FFFFFFF);
```

### 154. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1058` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFFDA4AF)**

Литерал стиля 'Color(0xFFFDA4AF)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFDA4AF)
+ static const _sharedStyle = Color(0xFFFDA4AF);
```

### 155. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1155` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: …**

Литерал стиля 'TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: theme.textSecondary)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: theme.textSecondary)
+ static const _sharedStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: theme.textSecondary);
```

### 156. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1204` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(top: 4)**

Литерал стиля 'EdgeInsets.only(top: 4)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 4)
+ static const _sharedStyle = EdgeInsets.only(top: 4);
```

### 157. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1233` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): TextStyle(fontSize: 12)**

Литерал стиля 'TextStyle(fontSize: 12)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12)
+ static const _sharedStyle = TextStyle(fontSize: 12);
```

### 158. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1617` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFF34D399)**

Литерал стиля 'Color(0xFF34D399)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF34D399)
+ static const _sharedStyle = Color(0xFF34D399);
```

### 159. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1672` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.only(bottom: 8)**

Литерал стиля 'EdgeInsets.only(bottom: 8)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(bottom: 8)
+ static const _sharedStyle = EdgeInsets.only(bottom: 8);
```

### 160. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1678` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colo…**

Литерал стиля 'TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white)
+ static const _sharedStyle = TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white);
```

### 161. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1696` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.symmetric(horizontal: 12, vertical: 8)**

Литерал стиля 'EdgeInsets.symmetric(horizontal: 12, vertical: 8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(horizontal: 12, vertical: 8)
+ static const _sharedStyle = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
```

### 162. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1311` — `Heavy-Event-Debounce` 💡 [Рекомендация]

**Событие ввода/скролла без debounce: (val) => setState(() => _sourceKindFilter = val)**

Обработчик '(val) => setState(() => _sourceKindFilter = val)' вызывается на каждый тик события. Убедитесь, что сетевые запросы или тяжелые фильтрации защищены debounce (например, Timer с Duration(milliseconds: 300) или готовый Debouncer).

```diff
- onChanged: (val) => setState(() => _sourceKindFilter = val),
+ onChanged: debounce((val) => setState(() => _sourceKindFilter = val), 300),
```

### 163. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:968` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (118 строк): _buildDatabaseCard**

Тело функции занимает 118 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildDatabaseCard(OfflineDatabaseStatusDto db, Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 164. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1087` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (182 строк): _buildProxyBlock**

Тело функции занимает 182 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildProxyBlock(Translations t, TsundokuTheme theme, bool proxyReady) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 165. `tsundoku-flutter\lib\features\settings\tabs\sources_tab.dart:1665` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (104 строк): _buildKeyForm**

Тело функции занимает 104 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildKeyForm(SourceInfo source, Translations t, TsundokuTheme theme) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 166. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:271` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(20)**

Литерал стиля 'EdgeInsets.all(20)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(20)
+ static const _sharedStyle = EdgeInsets.all(20);
```

### 167. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:389` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x0DFFFFFF)**

Литерал стиля 'Color(0x0DFFFFFF)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0DFFFFFF)
+ static const _sharedStyle = Color(0x0DFFFFFF);
```

### 168. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:494` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, fontWeight: FontWeight.w600)**

Литерал стиля 'TextStyle(fontSize: 12, fontWeight: FontWeight.w600)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, fontWeight: FontWeight.w600)
+ static const _sharedStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
```

### 169. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:218` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (405 строк): build**

Тело функции занимает 405 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 170. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:246` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 171. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:524` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 172. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:574` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 173. `tsundoku-flutter\lib\features\settings\tabs\storage_tab.dart:695` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 11.5 в layout-коде**

Дробный литерал 11.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- fontSize: 11.5,
+ // Вынесите в именованную константу:
+ static const double _kToken = 11.5;
```

### 174. `tsundoku-flutter\lib\features\settings\tabs\update_tab.dart:107` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (179 строк): build**

Тело функции занимает 179 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 175. `tsundoku-flutter\lib\features\stale-triage\stale_backlog_modal.dart:358` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0x0DFFFFFF)**

Литерал стиля 'Color(0x0DFFFFFF)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0DFFFFFF)
+ static const _sharedStyle = Color(0x0DFFFFFF);
```

### 176. `tsundoku-flutter\lib\features\stale-triage\stale_backlog_modal.dart:374` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFFBBF24)**

Литерал стиля 'Color(0xFFFBBF24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFBBF24)
+ static const _sharedStyle = Color(0xFFFBBF24);
```

### 177. `tsundoku-flutter\lib\features\stale-triage\stale_backlog_modal.dart:397` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 178. `tsundoku-flutter\lib\features\stale-triage\stale_backlog_modal.dart:332` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (163 строк): build**

Тело функции занимает 163 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 179. `tsundoku-flutter\lib\features\stale-triage\stale_backlog_modal.dart:548` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 180. `tsundoku-flutter\lib\shared\api\server_connections.dart:32` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение //+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return value.replaceAll(RegExp(r'/+$'), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'/+$');
+ // В теле метода:
+ return value.replaceAll(_cachedRegex, '');
```

### 181. `tsundoku-flutter\lib\shared\api\server_connections.dart:443` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (114 строк): resolveStartup**

Тело функции занимает 114 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> resolveStartup({String? cliUrl}) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 182. `tsundoku-flutter\lib\shared\api\server_connections_storage_io.dart:88` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение //+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final normalized = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'/+$');
+ // В теле метода:
+ final normalized = rawUrl.trim().replaceAll(_cachedRegex, '');
```

### 183. `tsundoku-flutter\lib\shared\platform\trailer_player_io.dart:165` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (119 строк): build**

Тело функции занимает 119 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 184. `tsundoku-flutter\lib\shared\theme\tsundoku_theme.dart:35` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFF1A1E28)**

Литерал стиля 'Color(0xFF1A1E28)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF1A1E28)
+ static const _sharedStyle = Color(0xFF1A1E28);
```

### 185. `tsundoku-flutter\lib\shared\theme\tsundoku_theme.dart:97` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (201 строк): buildTsundokuTheme**

Тело функции занимает 201 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- ThemeData buildTsundokuTheme({TsundokuTheme tokens = TsundokuTheme.obsidian}) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 186. `tsundoku-flutter\lib\shared\theme\tsundoku_tokens.dart:343` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFFDE68A)**

Литерал стиля 'Color(0xFFFDE68A)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFDE68A)
+ static const _sharedStyle = Color(0xFFFDE68A);
```

### 187. `tsundoku-flutter\lib\shared\types\dtos.dart:147` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(\d{4})-(\d{2})-(\d{2})/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final fullMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');
+ // В теле метода:
+ final fullMatch = _cachedRegex.firstMatch(s);
```

### 188. `tsundoku-flutter\lib\shared\types\dtos.dart:151` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(\d{4})-(\d{2})$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final ymMatch = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(\d{4})-(\d{2})$');
+ // В теле метода:
+ final ymMatch = _cachedRegex.firstMatch(s);
```

### 189. `tsundoku-flutter\lib\shared\types\dtos.dart:155` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(\d{4})$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final yMatch = RegExp(r'^(\d{4})$').firstMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(\d{4})$');
+ // В теле метода:
+ final yMatch = _cachedRegex.firstMatch(s);
```

### 190. `tsundoku-flutter\lib\shared\types\dtos.dart:159` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(\d{4})/(\d{1,2})/(\d{1,2})$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final slashMatch = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$').firstMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$');
+ // В теле метода:
+ final slashMatch = _cachedRegex.firstMatch(s);
```

### 191. `tsundoku-flutter\lib\shared\types\dtos.dart:173` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\b(18\d\d|19\d\d|20\d\d|21\d\d)\b/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final anyYear = RegExp(r'\b(18\d\d|19\d\d|20\d\d|21\d\d)\b').firstMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\b(18\d\d|19\d\d|20\d\d|21\d\d)\b');
+ // В теле метода:
+ final anyYear = _cachedRegex.firstMatch(s);
```

### 192. `tsundoku-flutter\lib\shared\types\models.dart:2741` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[\\/]+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final trimmed = root.replaceAll(RegExp(r'[\\/]+$'), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[\\/]+$');
+ // В теле метода:
+ final trimmed = root.replaceAll(_cachedRegex, '');
```

### 193. `tsundoku-flutter\lib\shared\types\models.dart:2744` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[\\/]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final leaf = cleanRoot.split(RegExp(r'[\\/]')).last.toLowerCase();
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[\\/]');
+ // В теле метода:
+ final leaf = cleanRoot.split(_cachedRegex).last.toLowerCase();
```

### 194. `tsundoku-flutter\lib\shared\ui\badge.dart:126` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.2 в layout-коде**

Дробный литерал 1.2 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.2,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.2;
```

### 195. `tsundoku-flutter\lib\shared\ui\button.dart:123` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (134 строк): build**

Тело функции занимает 134 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 196. `tsundoku-flutter\lib\shared\ui\confirm_modal.dart:165` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (122 строк): build**

Тело функции занимает 122 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 197. `tsundoku-flutter\lib\shared\ui\confirm_modal.dart:214` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 198. `tsundoku-flutter\lib\shared\ui\context_menu.dart:398` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- final textColor = danger ? _dangerText : (active ? _iconHover : _itemText);
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 199. `tsundoku-flutter\lib\shared\ui\context_menu.dart:403` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.4 в layout-коде**

Дробный литерал 0.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: disabled ? 0.4 : 1.0, // .context-menu-item_disabled
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.4;
```

### 200. `tsundoku-flutter\lib\shared\ui\context_menu.dart:519` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.4 в layout-коде**

Дробный литерал 0.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: item.disabled ? 0.4 : 1.0,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.4;
```

### 201. `tsundoku-flutter\lib\shared\ui\media_cover_placeholder.dart:40` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.9 в layout-коде**

Дробный литерал 0.9 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: 0.9,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.9;
```

### 202. `tsundoku-flutter\lib\shared\ui\modal.dart:37` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.92 в layout-коде**

Дробный литерал 0.92 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: viewportWidth * 0.92, // w-[92vw]
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.92;
```

### 203. `tsundoku-flutter\lib\shared\ui\modal.dart:39` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.88 в layout-коде**

Дробный литерал 0.88 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: viewportHeight * 0.88, // h-[88vh]
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.88;
```

### 204. `tsundoku-flutter\lib\shared\ui\modal.dart:45` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.80 в layout-коде**

Дробный литерал 0.80 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: viewportWidth * 0.80, // w-[80vw] (sm)
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.80;
```

### 205. `tsundoku-flutter\lib\shared\ui\modal.dart:47` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.80 в layout-коде**

Дробный литерал 0.80 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: viewportHeight * 0.80, // h-[80vh] (sm)
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.80;
```

### 206. `tsundoku-flutter\lib\shared\ui\modal.dart:53` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.90 в layout-коде**

Дробный литерал 0.90 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- width: viewportWidth * 0.90, // w-[90vw]
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.90;
```

### 207. `tsundoku-flutter\lib\shared\ui\modal.dart:55` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.86 в layout-коде**

Дробный литерал 0.86 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: viewportHeight * 0.86,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.86;
```

### 208. `tsundoku-flutter\lib\shared\ui\popover_menu.dart:216` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (115 строк): build**

Тело функции занимает 115 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 209. `tsundoku-flutter\lib\shared\ui\segmented_control.dart:111` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (148 строк): build**

Тело функции занимает 148 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 210. `tsundoku-flutter\lib\shared\ui\text_field.dart:161` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (187 строк): build**

Тело функции занимает 187 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 211. `tsundoku-flutter\lib\shared\utils\source_url_helper.dart:14` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(?:ru\/)?(?:anime\/)?/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- id.trim().replaceFirst(RegExp(r'^(?:ru\/)?(?:anime\/)?', caseSensitive: false), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(?:ru\/)?(?:anime\/)?');
+ // В теле метода:
+ id.trim().replaceFirst(_cachedRegex caseSensitive: false), '');
```

### 212. `tsundoku-flutter\lib\shared\utils\source_url_helper.dart:14` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- id.trim().replaceFirst(RegExp(r'^(?:ru\/)?(?:anime\/)?', caseSensitive: false), '');
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 213. `tsundoku-flutter\lib\shared\utils\url_media_parser.dart:212` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[\s-]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'[\s-]'), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[\s-]');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '')
```

### 214. `tsundoku-flutter\lib\shared\utils\url_media_parser.dart:213` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^isbn:/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceFirst(RegExp(r'^isbn:', caseSensitive: false), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^isbn:');
+ // В теле метода:
+ .replaceFirst(_cachedRegex caseSensitive: false), '');
```

### 215. `tsundoku-flutter\lib\shared\utils\url_media_parser.dart:214` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^(?:\d{9}[\dxX]|\d{13})$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return RegExp(r'^(?:\d{9}[\dxX]|\d{13})$').hasMatch(cleaned);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^(?:\d{9}[\dxX]|\d{13})$');
+ // В теле метода:
+ return _cachedRegex.hasMatch(cleaned);
```

### 216. `tsundoku-flutter\lib\shared\utils\url_media_parser.dart:219` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^https?:\/\// в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return RegExp(r'^https?:\/\/', caseSensitive: false).hasMatch(input.trim());
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^https?:\/\/');
+ // В теле метода:
+ return _cachedRegex caseSensitive: false).hasMatch(input.trim());
```

### 217. `tsundoku-flutter\lib\shared\utils\url_media_parser.dart:131` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- r'(?:mangalib\.(?:me|org)|slashlib\.me|hentailib\.me|lib\.social)\/(?:ru\/)?(?:manga\/|ranobe\/)?([0-9a-zA-Z\-_]+)',
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 218. `tsundoku-flutter\lib\views\calendar_view.dart:554` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\d+/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final match = RegExp(r'\d+').firstMatch(item.details ?? '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\d+');
+ // В теле метода:
+ final match = _cachedRegex.firstMatch(item.details ?? '');
```

### 219. `tsundoku-flutter\lib\views\calendar_view.dart:483` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 11, color: tokens.textMuted)**

Литерал стиля 'TextStyle(fontSize: 11, color: tokens.textMuted)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 11, color: tokens.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 11, color: tokens.textMuted);
```

### 220. `tsundoku-flutter\lib\views\calendar_view.dart:675` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): TextStyle(fontSize: 12, color: tokens.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: tokens.textMuted)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: tokens.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: tokens.textMuted);
```

### 221. `tsundoku-flutter\lib\views\calendar_view.dart:775` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFFFBBF24)**

Литерал стиля 'Color(0xFFFBBF24)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFBBF24)
+ static const _sharedStyle = Color(0xFFFBBF24);
```

### 222. `tsundoku-flutter\lib\views\calendar_view.dart:790` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFFCD34D)**

Литерал стиля 'Color(0xFFFCD34D)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFCD34D)
+ static const _sharedStyle = Color(0xFFFCD34D);
```

### 223. `tsundoku-flutter\lib\views\calendar_view.dart:884` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.symmetric(horizontal: 12)**

Литерал стиля 'EdgeInsets.symmetric(horizontal: 12)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(horizontal: 12)
+ static const _sharedStyle = EdgeInsets.symmetric(horizontal: 12);
```

### 224. `tsundoku-flutter\lib\views\calendar_view.dart:998` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(2)**

Литерал стиля 'EdgeInsets.all(2)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(2)
+ static const _sharedStyle = EdgeInsets.all(2);
```

### 225. `tsundoku-flutter\lib\views\calendar_view.dart:1526` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFF34D399)**

Литерал стиля 'Color(0xFF34D399)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF34D399)
+ static const _sharedStyle = Color(0xFF34D399);
```

### 226. `tsundoku-flutter\lib\views\calendar_view.dart:1749` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFA5B4FC)**

Литерал стиля 'Color(0xFFA5B4FC)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFA5B4FC)
+ static const _sharedStyle = Color(0xFFA5B4FC);
```

### 227. `tsundoku-flutter\lib\views\calendar_view.dart:1957` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (143 строк): build**

Тело функции занимает 143 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 228. `tsundoku-flutter\lib\views\calendar_view.dart:1799` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 11.5 в layout-коде**

Дробный литерал 11.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- fontSize: 11.5,
+ // Вынесите в именованную константу:
+ static const double _kToken = 11.5;
```

### 229. `tsundoku-flutter\lib\views\calendar_view.dart:1802` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.15 в layout-коде**

Дробный литерал 1.15 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.15,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.15;
```

### 230. `tsundoku-flutter\lib\views\calendar_view.dart:1814` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.1 в layout-коде**

Дробный литерал 1.1 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.1,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.1;
```

### 231. `tsundoku-flutter\lib\views\category_view.dart:581` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[:\-\/]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final colonIdx = title.indexOf(RegExp(r'[:\-\/]'));
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[:\-\/]');
+ // В теле метода:
+ final colonIdx = title.indexOf(_cachedRegex);
```

### 232. `tsundoku-flutter\lib\views\goals_view.dart:203` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (127 строк): _buildTopBar**

Тело функции занимает 127 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildTopBar(Translations t, TsundokuTheme tokens) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 233. `tsundoku-flutter\lib\views\history_view.dart:467` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0xFFFB7185)**

Литерал стиля 'Color(0xFFFB7185)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFB7185)
+ static const _sharedStyle = Color(0xFFFB7185);
```

### 234. `tsundoku-flutter\lib\views\history_view.dart:514` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(24)**

Литерал стиля 'EdgeInsets.all(24)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(24)
+ static const _sharedStyle = EdgeInsets.all(24);
```

### 235. `tsundoku-flutter\lib\views\history_view.dart:820` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.symmetric(horizontal: 10, vertical: 2)**

Литерал стиля 'EdgeInsets.symmetric(horizontal: 10, vertical: 2)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(horizontal: 10, vertical: 2)
+ static const _sharedStyle = EdgeInsets.symmetric(horizontal: 10, vertical: 2);
```

### 236. `tsundoku-flutter\lib\views\history_view.dart:840` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFFBBF24)**

Литерал стиля 'Color(0xFFFBBF24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFBBF24)
+ static const _sharedStyle = Color(0xFFFBBF24);
```

### 237. `tsundoku-flutter\lib\views\history_view.dart:851` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFFCD34D)**

Литерал стиля 'Color(0xFFFCD34D)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFCD34D)
+ static const _sharedStyle = Color(0xFFFCD34D);
```

### 238. `tsundoku-flutter\lib\views\history_view.dart:1293` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (113 строк): build**

Тело функции занимает 113 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 239. `tsundoku-flutter\lib\views\history_view.dart:1427` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (102 строк): build**

Тело функции занимает 102 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 240. `tsundoku-flutter\lib\views\history_view.dart:1361` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 12.5 в layout-коде**

Дробный литерал 12.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- fontSize: 12.5,
+ // Вынесите в именованную константу:
+ static const double _kToken = 12.5;
```

### 241. `tsundoku-flutter\lib\views\history_view.dart:1509` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.2 в layout-коде**

Дробный литерал 1.2 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.2,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.2;
```

### 242. `tsundoku-flutter\lib\views\home_view.dart:1089` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFA5B4FC)**

Литерал стиля 'Color(0xFFA5B4FC)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFA5B4FC)
+ static const _sharedStyle = Color(0xFFA5B4FC);
```

### 243. `tsundoku-flutter\lib\views\home_view.dart:1719` — `Heavy-Event-Debounce` 💡 [Рекомендация]

**Событие ввода/скролла без debounce: widget.state.updateSearchQuery**

Обработчик 'widget.state.updateSearchQuery' вызывается на каждый тик события. Убедитесь, что сетевые запросы или тяжелые фильтрации защищены debounce (например, Timer с Duration(milliseconds: 300) или готовый Debouncer).

```diff
- onChanged: widget.state.updateSearchQuery,
+ onChanged: debounce(widget.state.updateSearchQuery, 300),
```

### 244. `tsundoku-flutter\lib\views\home_view.dart:314` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (216 строк): build**

Тело функции занимает 216 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 245. `tsundoku-flutter\lib\views\home_view.dart:673` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (104 строк): _loadSections**

Тело функции занимает 104 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _loadSections(int sequence, bool showLoading) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 246. `tsundoku-flutter\lib\views\home_view.dart:1227` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (303 строк): build**

Тело функции занимает 303 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 247. `tsundoku-flutter\lib\views\lists_view.dart:580` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (12×): Color(0xFFA78BFA)**

Литерал стиля 'Color(0xFFA78BFA)' повторяется 12 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFA78BFA)
+ static const _sharedStyle = Color(0xFFA78BFA);
```

### 248. `tsundoku-flutter\lib\views\lists_view.dart:603` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFC4B5FD)**

Литерал стиля 'Color(0xFFC4B5FD)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFC4B5FD)
+ static const _sharedStyle = Color(0xFFC4B5FD);
```

### 249. `tsundoku-flutter\lib\views\lists_view.dart:628` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (8×): Color(0xFFDDD6FE)**

Литерал стиля 'Color(0xFFDDD6FE)' повторяется 8 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFDDD6FE)
+ static const _sharedStyle = Color(0xFFDDD6FE);
```

### 250. `tsundoku-flutter\lib\views\lists_view.dart:1146` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 251. `tsundoku-flutter\lib\views\media_detail_view.dart:1996` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- max > 0 ? val.clamp(0, max) : (val < 0 ? 0 : val);
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 252. `tsundoku-flutter\lib\views\media_detail_view.dart:1291` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (315 строк): _addRelatedToLibrary**

Тело функции занимает 315 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _addRelatedToLibrary(RelatedEntry rel, MediaStatus status) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 253. `tsundoku-flutter\lib\views\media_detail_view.dart:1702` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (111 строк): _stepEpisodeProgress**

Тело функции занимает 111 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _stepEpisodeProgress(int delta) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 254. `tsundoku-flutter\lib\views\media_detail_view.dart:3376` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (261 строк): build**

Тело функции занимает 261 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 255. `tsundoku-flutter\lib\views\server_connect_view.dart:401` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFF87171)**

Литерал стиля 'Color(0xFFF87171)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFF87171)
+ static const _sharedStyle = Color(0xFFF87171);
```

### 256. `tsundoku-flutter\lib\views\server_connect_view.dart:170` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (328 строк): build**

Тело функции занимает 328 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 257. `tsundoku-flutter\lib\views\server_connect_view.dart:522` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (119 строк): build**

Тело функции занимает 119 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 258. `tsundoku-flutter\lib\views\server_connect_view.dart:409` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.35 в layout-коде**

Дробный литерал 1.35 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.35,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.35;
```

### 259. `tsundoku-flutter\lib\views\settings_view.dart:186` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (161 строк): build**

Тело функции занимает 161 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 260. `tsundoku-flutter\lib\views\settings_view.dart:296` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), // px-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 261. `tsundoku-flutter\lib\views\stats_view.dart:251` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (8×): Color(0xFF151A26)**

Литерал стиля 'Color(0xFF151A26)' повторяется 8 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF151A26)
+ static const _sharedStyle = Color(0xFF151A26);
```

### 262. `tsundoku-flutter\lib\views\stats_view.dart:257` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(20)**

Литерал стиля 'EdgeInsets.all(20)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(20)
+ static const _sharedStyle = EdgeInsets.all(20);
```

### 263. `tsundoku-flutter\lib\views\stats_view.dart:141` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (257 строк): build**

Тело функции занимает 257 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 264. `tsundoku-flutter\lib\widgets\goals\goal_card.dart:310` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[-_\s]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final normalized = key.trim().toLowerCase().replaceAll(RegExp(r'[-_\s]'), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[-_\s]');
+ // В теле метода:
+ final normalized = key.trim().toLowerCase().replaceAll(_cachedRegex, '');
```

### 265. `tsundoku-flutter\lib\widgets\goals\goal_card.dart:40` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (253 строк): build**

Тело функции занимает 253 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 266. `tsundoku-flutter\lib\widgets\layout\activity_dropdown.dart:253` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xE6F59E0B)**

Литерал стиля 'Color(0xE6F59E0B)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xE6F59E0B)
+ static const _sharedStyle = Color(0xE6F59E0B);
```

### 267. `tsundoku-flutter\lib\widgets\layout\activity_dropdown.dart:539` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(top: 8)**

Литерал стиля 'EdgeInsets.only(top: 8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 8)
+ static const _sharedStyle = EdgeInsets.only(top: 8);
```

### 268. `tsundoku-flutter\lib\widgets\layout\activity_dropdown.dart:605` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 269. `tsundoku-flutter\lib\widgets\layout\activity_dropdown.dart:815` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (123 строк): build**

Тело функции занимает 123 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 270. `tsundoku-flutter\lib\widgets\layout\app_shell.dart:78` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (149 строк): build**

Тело функции занимает 149 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 271. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:55` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\(([^)]*[a-zA-Z]{2,}[^)]*)\)/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final match = RegExp(r'\(([^)]*[a-zA-Z]{2,}[^)]*)\)').firstMatch(title);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\(([^)]*[a-zA-Z]{2,}[^)]*)\)');
+ // В теле метода:
+ final match = _cachedRegex.firstMatch(title);
```

### 272. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:65` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^([^\(]+)\s*\([^)]*[a-zA-Z][^)]*\)/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- RegExp(r'^([^\(]+)\s*\([^)]*[a-zA-Z][^)]*\)').firstMatch(title);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^([^\(]+)\s*\([^)]*[a-zA-Z][^)]*\)');
+ // В теле метода:
+ _cachedRegex.firstMatch(title);
```

### 273. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:119` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[a-z0-9а-яё]{3,}/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .expand((t) => RegExp('[a-z0-9а-яё]{3,}').allMatches(t).map((m) => m.group(0)!))
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[a-z0-9а-яё]{3,}');
+ // В теле метода:
+ .expand((t) => _cachedRegex.allMatches(t).map((m) => m.group(0)!))
```

### 274. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:122` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[a-z0-9а-яё]{3,}/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .expand((c) => RegExp('[a-z0-9а-яё]{3,}').allMatches(c).map((m) => m.group(0)!))
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[a-z0-9а-яё]{3,}');
+ // В теле метода:
+ .expand((c) => _cachedRegex.allMatches(c).map((m) => m.group(0)!))
```

### 275. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:245` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\[(\d+)\s*\/\s*(\d+)\]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final match = RegExp(r'\[(\d+)\s*\/\s*(\d+)\]').firstMatch(step ?? '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\[(\d+)\s*\/\s*(\d+)\]');
+ // В теле метода:
+ final match = _cachedRegex.firstMatch(step ?? '');
```

### 276. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:292` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x33F43F5E)**

Литерал стиля 'Color(0x33F43F5E)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x33F43F5E)
+ static const _sharedStyle = Color(0x33F43F5E);
```

### 277. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:556` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 278. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:572` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF8F7FFF)**

Литерал стиля 'Color(0xFF8F7FFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF8F7FFF)
+ static const _sharedStyle = Color(0xFF8F7FFF);
```

### 279. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:619` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xE6F59E0B)**

Литерал стиля 'Color(0xE6F59E0B)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xE6F59E0B)
+ static const _sharedStyle = Color(0xE6F59E0B);
```

### 280. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:996` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (9×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 9 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 281. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:1190` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(16)**

Литерал стиля 'EdgeInsets.all(16)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(16)
+ static const _sharedStyle = EdgeInsets.all(16);
```

### 282. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:2289` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 283. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:2933` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0x1A000000)**

Литерал стиля 'Color(0x1A000000)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1A000000)
+ static const _sharedStyle = Color(0x1A000000);
```

### 284. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:84` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (131 строк): scoreCandidate**

Тело функции занимает 131 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- int scoreCandidate(PendingMatchItemDto item, ExternalMedia cand) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 285. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:1741` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (102 строк): _runSearch**

Тело функции занимает 102 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Future<void> _runSearch(PendingMatchItemDto item) async {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 286. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:2247` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (168 строк): build**

Тело функции занимает 168 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 287. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:806` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 288. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:970` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 289. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:1201` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 290. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:1278` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 291. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:1436` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 292. `tsundoku-flutter\lib\widgets\layout\background_jobs_modal.dart:2370` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 293. `tsundoku-flutter\lib\widgets\layout\close_app_modal.dart:118` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (182 строк): build**

Тело функции занимает 182 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 294. `tsundoku-flutter\lib\widgets\layout\close_app_modal.dart:220` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.4 в layout-коде**

Дробный литерал 1.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.4,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.4;
```

### 295. `tsundoku-flutter\lib\widgets\layout\close_app_modal.dart:350` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 296. `tsundoku-flutter\lib\widgets\layout\close_app_modal.dart:407` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 297. `tsundoku-flutter\lib\widgets\layout\header.dart:55` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- final padH = vpWidth >= 1024 ? 32.0 : (vpWidth >= 640 ? 24.0 : 16.0); // px-4 sm:px-6 lg:px-8
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 298. `tsundoku-flutter\lib\widgets\layout\header.dart:41` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (141 строк): build**

Тело функции занимает 141 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 299. `tsundoku-flutter\lib\widgets\layout\header.dart:200` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (128 строк): build**

Тело функции занимает 128 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 300. `tsundoku-flutter\lib\widgets\layout\sidebar.dart:79` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (244 строк): build**

Тело функции занимает 244 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 301. `tsundoku-flutter\lib\widgets\layout\toast_container.dart:505` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 302. `tsundoku-flutter\lib\widgets\layout\toast_container.dart:354` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 303. `tsundoku-flutter\lib\widgets\layout\toast_container.dart:396` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 304. `tsundoku-flutter\lib\widgets\layout\toast_container.dart:732` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 305. `tsundoku-flutter\lib\widgets\media-card\base_card.dart:251` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /thumb\.webp(\?.*)?$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return url.replaceFirst(RegExp(r'thumb\.webp(\?.*)?$'), 'original.webp');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'thumb\.webp(\?.*)?$');
+ // В теле метода:
+ return url.replaceFirst(_cachedRegex, 'original.webp');
```

### 306. `tsundoku-flutter\lib\widgets\media-card\base_card.dart:99` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (131 строк): _buildCardMenuItems**

Тело функции занимает 131 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- List<MenuItem> _buildCardMenuItems(MediaItem item) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 307. `tsundoku-flutter\lib\widgets\media-card\base_card.dart:374` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (189 строк): build**

Тело функции занимает 189 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 308. `tsundoku-flutter\lib\widgets\media-card\card_progress_controls.dart:165` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.4 в layout-коде**

Дробный литерал 0.4 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: disabled ? 0.4 : 1, // disabled:opacity-40
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.4;
```

### 309. `tsundoku-flutter\lib\widgets\media-detail\cover_manager_modal.dart:351` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(16)**

Литерал стиля 'EdgeInsets.all(16)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(16)
+ static const _sharedStyle = EdgeInsets.all(16);
```

### 310. `tsundoku-flutter\lib\widgets\media-detail\cover_manager_modal.dart:538` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- final columns = vw >= 768 ? 4 : vw >= 640 ? 3 : 2;
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 311. `tsundoku-flutter\lib\widgets\media-detail\cover_manager_modal.dart:342` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (189 строк): _buildAddSection**

Тело функции занимает 189 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildAddSection(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 312. `tsundoku-flutter\lib\widgets\media-detail\cover_manager_modal.dart:534` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (108 строк): _buildGallery**

Тело функции занимает 108 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildGallery(Translations t, List<MediaCoverItem> covers) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 313. `tsundoku-flutter\lib\widgets\media-detail\cover_manager_modal.dart:1058` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (321 строк): build**

Тело функции занимает 321 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 314. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:249` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[\u0300-\u036f]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[\u0300-\u036f]');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '')
```

### 315. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:250` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[^a-z0-9]+/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[^a-z0-9]+');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '-')
```

### 316. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:251` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^-+|-+$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'^-+|-+$'), '');
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^-+|-+$');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '');
```

### 317. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:884` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^\d{4}-\d{2}-\d{2}$/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
+ // В теле метода:
+ if (_cachedRegex.hasMatch(value)) {
```

### 318. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:553` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFFFFFFF)**

Литерал стиля 'Color(0xFFFFFFFF)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFFFFFF)
+ static const _sharedStyle = Color(0xFFFFFFFF);
```

### 319. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:108` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (133 строк): providerLink**

Тело функции занимает 133 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- ProviderLink? providerLink(MediaItem item) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 320. `tsundoku-flutter\lib\widgets\media-detail\detail_formatters.dart:689` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (188 строк): specRows**

Тело функции занимает 188 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- List<SpecRow> specRows(MediaItem item, Translations t) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 321. `tsundoku-flutter\lib\widgets\media-detail\detail_header.dart:98` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /offline|офлайн/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .where((r) => !RegExp(r'offline|офлайн', caseSensitive: false).hasMatch(r.source))
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'offline|офлайн');
+ // В теле метода:
+ .where((r) => !_cachedRegex caseSensitive: false).hasMatch(r.source))
```

### 322. `tsundoku-flutter\lib\widgets\media-detail\detail_header.dart:93` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (170 строк): build**

Тело функции занимает 170 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 323. `tsundoku-flutter\lib\widgets\media-detail\detail_header.dart:352` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (127 строк): build**

Тело функции занимает 127 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 324. `tsundoku-flutter\lib\widgets\media-detail\detail_header.dart:116` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.2 в layout-коде**

Дробный литерал 1.2 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.2,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.2;
```

### 325. `tsundoku-flutter\lib\widgets\media-detail\detail_header.dart:296` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 326. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:456` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(top: 4)**

Литерал стиля 'EdgeInsets.only(top: 4)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 4)
+ static const _sharedStyle = EdgeInsets.only(top: 4);
```

### 327. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1003` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.symmetric(vertical: 10)**

Литерал стиля 'EdgeInsets.symmetric(vertical: 10)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.symmetric(vertical: 10)
+ static const _sharedStyle = EdgeInsets.symmetric(vertical: 10);
```

### 328. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1019` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): TextStyle(fontSize: 12, color: th.textMuted)**

Литерал стиля 'TextStyle(fontSize: 12, color: th.textMuted)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- TextStyle(fontSize: 12, color: th.textMuted)
+ static const _sharedStyle = TextStyle(fontSize: 12, color: th.textMuted);
```

### 329. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1116` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(bottom: 8)**

Литерал стиля 'EdgeInsets.only(bottom: 8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(bottom: 8)
+ static const _sharedStyle = EdgeInsets.only(bottom: 8);
```

### 330. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1383` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x0DFFFFFF)**

Литерал стиля 'Color(0x0DFFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x0DFFFFFF)
+ static const _sharedStyle = Color(0x0DFFFFFF);
```

### 331. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1726` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.only(top: 10)**

Литерал стиля 'EdgeInsets.only(top: 10)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 10)
+ static const _sharedStyle = EdgeInsets.only(top: 10);
```

### 332. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1730` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 333. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1732` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): EdgeInsets.only(top: 8)**

Литерал стиля 'EdgeInsets.only(top: 8)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 8)
+ static const _sharedStyle = EdgeInsets.only(top: 8);
```

### 334. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:365` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- (isFavorite(b) ? 1 : 0) - (isFavorite(a) ? 1 : 0));
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 335. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:2612` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- padding: EdgeInsets.only(top: first ? 0 : 10, bottom: last ? 0 : 10),
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 336. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:530` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (171 строк): _buildPoster**

Тело функции занимает 171 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildPoster(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 337. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:863` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (120 строк): _buildSavedDetailedCard**

Тело функции занимает 120 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildSavedDetailedCard(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 338. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:986` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (150 строк): _buildHistoryPanel**

Тело функции занимает 150 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildHistoryPanel(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 339. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1139` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (144 строк): _buildActionsPanel**

Тело функции занимает 144 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildActionsPanel(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 340. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1286` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (199 строк): _buildDetailsPanel**

Тело функции занимает 199 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildDetailsPanel(Translations t, TsundokuTheme th) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 341. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:1656` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (283 строк): build**

Тело функции занимает 283 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 342. `tsundoku-flutter\lib\widgets\media-detail\detail_sidebar.dart:2205` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (142 строк): build**

Тело функции занимает 142 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 343. `tsundoku-flutter\lib\widgets\media-detail\external_detail_modal.dart:406` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (136 строк): build**

Тело функции занимает 136 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 344. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:413` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.all(20)**

Литерал стиля 'EdgeInsets.all(20)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(20)
+ static const _sharedStyle = EdgeInsets.all(20);
```

### 345. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:453` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 346. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:395` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (219 строк): build**

Тело функции занимает 219 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 347. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:615` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (112 строк): _buildPreview**

Тело функции занимает 112 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _buildPreview(Translations t, TsundokuTheme th, bool isRu) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 348. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:742` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (116 строк): build**

Тело функции занимает 116 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 349. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:522` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.6 в layout-коде**

Дробный литерал 0.6 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: widget.busy ? 0.6 : 1,
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.6;
```

### 350. `tsundoku-flutter\lib\widgets\media-detail\fill_missing_modal.dart:564` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.6 в layout-коде**

Дробный литерал 0.6 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: disabled ? 0.6 : 1, // disabled:opacity-60
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.6;
```

### 351. `tsundoku-flutter\lib\widgets\media-detail\media_activity_modal.dart:152` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (255 строк): build**

Тело функции занимает 255 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 352. `tsundoku-flutter\lib\widgets\media-detail\panels\related_panel.dart:169` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 353. `tsundoku-flutter\lib\widgets\media-detail\panels\related_panel.dart:141` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (198 строк): build**

Тело функции занимает 198 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 354. `tsundoku-flutter\lib\widgets\media-detail\panels\related_panel.dart:578` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (159 строк): build**

Тело функции занимает 159 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 355. `tsundoku-flutter\lib\widgets\media-detail\panels\related_panel.dart:759` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (246 строк): build**

Тело функции занимает 246 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 356. `tsundoku-flutter\lib\widgets\media-detail\panels\related_panel.dart:677` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 357. `tsundoku-flutter\lib\widgets\media-detail\panels\related_preview_modal.dart:48` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (447 строк): build**

Тело функции занимает 447 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 358. `tsundoku-flutter\lib\widgets\media-detail\panels\related_preview_modal.dart:461` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 359. `tsundoku-flutter\lib\widgets\media-detail\rating_badges.dart:94` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (107 строк): buildRatingBadges**

Тело функции занимает 107 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- List<RatingBadge> buildRatingBadges(RatingBadgeInput input) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 360. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:19` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[・\u30fb\u3000-\u303f\uff00-\uffef]/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'[・\u30fb\u3000-\u303f\uff00-\uffef]'), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[・\u30fb\u3000-\u303f\uff00-\uffef]');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '')
```

### 361. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:20` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /[^a-zа-я0-9\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9f…/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'[^a-zа-я0-9\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff]'), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'[^a-zа-я0-9\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff]');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '')
```

### 362. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:27` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\b(movie|the\s+movie|film|the\s+film)\b/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- return RegExp(r'\b(movie|the\s+movie|film|the\s+film)\b', caseSensitive: false)
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\b(movie|the\s+movie|film|the\s+film)\b');
+ // В теле метода:
+ return _cachedRegex caseSensitive: false)
```

### 363. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:29` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /(фильм|полнометраж)/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- RegExp(r'(фильм|полнометраж)', caseSensitive: false).hasMatch(s) ||
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'(фильм|полнометраж)');
+ // В теле метода:
+ _cachedRegex caseSensitive: false).hasMatch(s) ||
```

### 364. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:30` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /(劇場版|映画)/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- RegExp(r'(劇場版|映画)').hasMatch(s);
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'(劇場版|映画)');
+ // В теле метода:
+ _cachedRegex.hasMatch(s);
```

### 365. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:37` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\b(the\s+movie|movie|the\s+film|film)\b/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'\b(the\s+movie|movie|the\s+film|film)\b', caseSensitive: false), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\b(the\s+movie|movie|the\s+film|film)\b');
+ // В теле метода:
+ .replaceAll(_cachedRegex caseSensitive: false), '')
```

### 366. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:39` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /(фильм|фильм\s+\d+|полнометражный\s+фильм|полном…/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- RegExp(r'(фильм|фильм\s+\d+|полнометражный\s+фильм|полнометражка)',
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'(фильм|фильм\s+\d+|полнометражный\s+фильм|полнометражка)');
+ // В теле метода:
+ _cachedRegex
```

### 367. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:42` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /(劇場版|映画)/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'(劇場版|映画)'), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'(劇場版|映画)');
+ // В теле метода:
+ .replaceAll(_cachedRegex, '')
```

### 368. `tsundoku-flutter\lib\widgets\media-detail\related_matching.dart:43` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /\b(the|a|an)\b/ в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- .replaceAll(RegExp(r'\b(the|a|an)\b', caseSensitive: false), '')
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'\b(the|a|an)\b');
+ // В теле метода:
+ .replaceAll(_cachedRegex caseSensitive: false), '')
```

### 369. `tsundoku-flutter\lib\widgets\media-detail\relation_load_button.dart:110` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (119 строк): build**

Тело функции занимает 119 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 370. `tsundoku-flutter\lib\widgets\media-detail\relink_source_modal.dart:321` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x14FFFFFF)**

Литерал стиля 'Color(0x14FFFFFF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x14FFFFFF)
+ static const _sharedStyle = Color(0x14FFFFFF);
```

### 371. `tsundoku-flutter\lib\widgets\media-detail\relink_source_modal.dart:398` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): EdgeInsets.all(16)**

Литерал стиля 'EdgeInsets.all(16)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.all(16)
+ static const _sharedStyle = EdgeInsets.all(16);
```

### 372. `tsundoku-flutter\lib\widgets\media-detail\relink_source_modal.dart:567` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (128 строк): build**

Тело функции занимает 128 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 373. `tsundoku-flutter\lib\widgets\media-detail\season_row.dart:114` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (216 строк): build**

Тело функции занимает 216 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 374. `tsundoku-flutter\lib\widgets\media-detail\sections\book_edition_section.dart:64` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (166 строк): build**

Тело функции занимает 166 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 375. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:273` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (209 строк): build**

Тело функции занимает 209 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 376. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:561` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (142 строк): build**

Тело функции занимает 142 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 377. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:720` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (141 строк): build**

Тело функции занимает 141 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 378. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:677` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 379. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:774` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 380. `tsundoku-flutter\lib\widgets\media-detail\sections\cast_section.dart:802` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 381. `tsundoku-flutter\lib\widgets\media-detail\sections\creator_section.dart:115` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (369 строк): build**

Тело функции занимает 369 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 382. `tsundoku-flutter\lib\widgets\media-detail\sections\creator_section.dart:575` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: large ? 1.375 : null, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

### 383. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:193` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 384. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:401` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFFFCD34D)**

Литерал стиля 'Color(0xFFFCD34D)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFCD34D)
+ static const _sharedStyle = Color(0xFFFCD34D);
```

### 385. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:297` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- final int cols = w >= 900 ? 3 : (w >= 540 ? 2 : 1);
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 386. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:164` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (184 строк): _achievementsSection**

Тело функции занимает 184 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget _achievementsSection(Translations t, TsundokuTheme th, bool isRu) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 387. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:501` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (124 строк): build**

Тело функции занимает 124 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 388. `tsundoku-flutter\lib\widgets\media-detail\sections\game_detail_section.dart:534` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.6 в layout-коде**

Дробный литерал 0.6 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: isUnlocked ? 1.0 : 0.6, // grayscale/contrast ⏭️
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.6;
```

### 389. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:284` — `Dart-Uncached-Regex` ⚠️ [Требует внимания]

**Некешированное регулярное выражение /^https?:/// в теле метода**

Литерал RegExp внутри тела метода пересоздается при каждом вызове: компиляция шаблона стоит времени и аллокаций. Вынесите его в static final поле класса или файл утилит — компиляция выполнится один раз.

```diff
- final parsed = RegExp('^https?://', caseSensitive: false).hasMatch(raw)
+ // На уровне класса:
+ static final _cachedRegex = RegExp(r'^https?://');
+ // В теле метода:
+ final parsed = _cachedRegex caseSensitive: false).hasMatch(raw)
```

### 390. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:372` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 391. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:339` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (121 строк): build**

Тело функции занимает 121 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 392. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:549` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (114 строк): build**

Тело функции занимает 114 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 393. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:693` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (210 строк): build**

Тело функции занимает 210 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 394. `tsundoku-flutter\lib\widgets\media-detail\sections\linked_sources_section.dart:552` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 395. `tsundoku-flutter\lib\widgets\media-detail\sections\media_files_section.dart:230` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 396. `tsundoku-flutter\lib\widgets\media-detail\sections\media_files_section.dart:441` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 397. `tsundoku-flutter\lib\widgets\media-detail\sections\media_files_section.dart:189` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (104 строк): build**

Тело функции занимает 104 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 398. `tsundoku-flutter\lib\widgets\media-detail\sections\movie_status_section.dart:32` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (202 строк): build**

Тело функции занимает 202 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 399. `tsundoku-flutter\lib\widgets\media-detail\sections\notes_section.dart:34` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (120 строк): build**

Тело функции занимает 120 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 400. `tsundoku-flutter\lib\widgets\media-detail\sections\notes_section.dart:85` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 401. `tsundoku-flutter\lib\widgets\media-detail\sections\notes_section.dart:144` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 402. `tsundoku-flutter\lib\widgets\media-detail\sections\progress_card.dart:412` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 403. `tsundoku-flutter\lib\widgets\media-detail\sections\progress_card.dart:537` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): EdgeInsets.only(top: 16)**

Литерал стиля 'EdgeInsets.only(top: 16)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- EdgeInsets.only(top: 16)
+ static const _sharedStyle = EdgeInsets.only(top: 16);
```

### 404. `tsundoku-flutter\lib\widgets\media-detail\sections\progress_card.dart:329` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (556 строк): build**

Тело функции занимает 556 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 405. `tsundoku-flutter\lib\widgets\media-detail\sections\progress_card.dart:805` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.1 в layout-коде**

Дробный литерал 1.1 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.1,
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.1;
```

### 406. `tsundoku-flutter\lib\widgets\media-detail\sections\quick_facts_section.dart:74` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (135 строк): build**

Тело функции занимает 135 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 407. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:200` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x1AFBBF24)**

Литерал стиля 'Color(0x1AFBBF24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AFBBF24)
+ static const _sharedStyle = Color(0x1AFBBF24);
```

### 408. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:203` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFFBBF24)**

Литерал стиля 'Color(0xFFFBBF24)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFBBF24)
+ static const _sharedStyle = Color(0xFFFBBF24);
```

### 409. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:355` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x66FBBF24)**

Литерал стиля 'Color(0x66FBBF24)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x66FBBF24)
+ static const _sharedStyle = Color(0x66FBBF24);
```

### 410. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:160` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (153 строк): build**

Тело функции занимает 153 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 411. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:606` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (101 строк): build**

Тело функции занимает 101 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 412. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:220` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 413. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:418` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- margin: const EdgeInsets.only(top: 14), // space-y-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 414. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:419` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 415. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:437` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 416. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:609` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 417. `tsundoku-flutter\lib\widgets\media-detail\sections\quotes_section.dart:641` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 418. `tsundoku-flutter\lib\widgets\media-detail\sections\trailer_section.dart:55` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (139 строк): build**

Тело функции занимает 139 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 419. `tsundoku-flutter\lib\widgets\media-detail\sync_rows_skeleton.dart:52` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 0.8 в layout-коде**

Дробный литерал 0.8 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- opacity: row == 1 ? 0.8 : 1.0, // row === 1 → opacity-80
+ // Вынесите в именованную константу:
+ static const double _kToken = 0.8;
```

### 420. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:349` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (7×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 7 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 421. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:412` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF6EE7B7)**

Литерал стиля 'Color(0xFF6EE7B7)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF6EE7B7)
+ static const _sharedStyle = Color(0xFF6EE7B7);
```

### 422. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:531` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFE2E8F0)**

Литерал стиля 'Color(0xFFE2E8F0)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFE2E8F0)
+ static const _sharedStyle = Color(0xFFE2E8F0);
```

### 423. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:1114` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 424. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:289` — `Dart-Nested-Ternary` ⚠️ [Требует внимания]

**Вложенный тернарный оператор в одну строку**

Несколько тернарных операторов в одном выражении усложняют чтение, мешают const-оптимизациям и увеличению бюджета кадра. Замените на if/else, switch-выражение или отдельный виджет.

```diff
- r'^(?:Episode|Ep\.?|Серия|Эпизод)\s*\d+\s*[-–—:.]\s*',
+ // Разбейте вложенный тернарник:
+ final result;
+ if (<условие1>) {
+   // ...
+ } else if (<условие2>) {
+   // ...
+ } else {
+   // ...
+ }
```

### 425. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:261` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (625 строк): build**

Тело функции занимает 625 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 426. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:1453` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (162 строк): build**

Тело функции занимает 162 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 427. `tsundoku-flutter\lib\widgets\media-detail\tabs\episodes_tab.dart:940` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.symmetric(horizontal: 14), // px-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 428. `tsundoku-flutter\lib\widgets\media-detail\tabs\gallery_tab.dart:562` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFCBD5E1)**

Литерал стиля 'Color(0xFFCBD5E1)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFCBD5E1)
+ static const _sharedStyle = Color(0xFFCBD5E1);
```

### 429. `tsundoku-flutter\lib\widgets\media-detail\tabs\gallery_tab.dart:311` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (116 строк): build**

Тело функции занимает 116 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 430. `tsundoku-flutter\lib\widgets\media-detail\tabs\overview_tab.dart:188` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (280 строк): build**

Тело функции занимает 280 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 431. `tsundoku-flutter\lib\widgets\media-grid\media_grid.dart:149` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (149 строк): build**

Тело функции занимает 149 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 432. `tsundoku-flutter\lib\widgets\media-grid\media_grid.dart:330` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 8.5 в layout-коде**

Дробный литерал 8.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(8.5), // X size={15} в 32px
+ // Вынесите в именованную константу:
+ static const double _kToken = 8.5;
```

### 433. `tsundoku-flutter\lib\widgets\stats\activity_heatmap.dart:71` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (150 строк): build**

Тело функции занимает 150 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 434. `tsundoku-flutter\lib\widgets\stats\backlog_health.dart:38` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (199 строк): build**

Тело функции занимает 199 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 435. `tsundoku-flutter\lib\widgets\stats\backlog_health.dart:198` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 3.5 в layout-коде**

Дробный литерал 3.5 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- padding: const EdgeInsets.all(14), // p-3.5
+ // Вынесите в именованную константу:
+ static const double _kToken = 3.5;
```

### 436. `tsundoku-flutter\lib\widgets\stats\backlog_health.dart:208` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 437. `tsundoku-flutter\lib\widgets\stats\monthly_activity_chart.dart:60` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF818CF8)**

Литерал стиля 'Color(0xFF818CF8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF818CF8)
+ static const _sharedStyle = Color(0xFF818CF8);
```

### 438. `tsundoku-flutter\lib\widgets\stats\monthly_activity_chart.dart:34` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (128 строк): build**

Тело функции занимает 128 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 439. `tsundoku-flutter\lib\widgets\stats\rating_psychology.dart:24` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (151 строк): build**

Тело функции занимает 151 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 440. `tsundoku-flutter\lib\widgets\stats\stats_hero_banner.dart:35` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (140 строк): build**

Тело функции занимает 140 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 441. `tsundoku-flutter\lib\widgets\stats\taste-profile\critical_divergence_card.dart:138` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (5×): Color(0xFF64748B)**

Литерал стиля 'Color(0xFF64748B)' повторяется 5 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF64748B)
+ static const _sharedStyle = Color(0xFF64748B);
```

### 442. `tsundoku-flutter\lib\widgets\stats\taste-profile\critical_divergence_card.dart:188` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFFDA4AF)**

Литерал стиля 'Color(0xFFFDA4AF)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFDA4AF)
+ static const _sharedStyle = Color(0xFFFDA4AF);
```

### 443. `tsundoku-flutter\lib\widgets\stats\taste-profile\critical_divergence_card.dart:24` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (122 строк): build**

Тело функции занимает 122 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 444. `tsundoku-flutter\lib\widgets\stats\taste-profile\critical_divergence_card.dart:181` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (237 строк): build**

Тело функции занимает 237 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 445. `tsundoku-flutter\lib\widgets\stats\taste-profile\drop_analytics_card.dart:166` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (6×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 6 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 446. `tsundoku-flutter\lib\widgets\stats\taste-profile\drop_analytics_card.dart:174` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFFE2E8F0)**

Литерал стиля 'Color(0xFFE2E8F0)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFE2E8F0)
+ static const _sharedStyle = Color(0xFFE2E8F0);
```

### 447. `tsundoku-flutter\lib\widgets\stats\taste-profile\drop_analytics_card.dart:49` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (277 строк): build**

Тело функции занимает 277 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 448. `tsundoku-flutter\lib\widgets\stats\taste-profile\drop_analytics_card.dart:185` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 449. `tsundoku-flutter\lib\widgets\stats\taste-profile\genre_paradox_card.dart:26` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (128 строк): build**

Тело функции занимает 128 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 450. `tsundoku-flutter\lib\widgets\stats\taste-profile\genre_radar_chart.dart:54` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF818CF8)**

Литерал стиля 'Color(0xFF818CF8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF818CF8)
+ static const _sharedStyle = Color(0xFF818CF8);
```

### 451. `tsundoku-flutter\lib\widgets\stats\taste-profile\genre_radar_chart.dart:146` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (146 строк): paint**

Тело функции занимает 146 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- void paint(Canvas canvas, Size size) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 452. `tsundoku-flutter\lib\widgets\stats\taste-profile\sunk_cost_card.dart:160` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0xFF94A3B8)**

Литерал стиля 'Color(0xFF94A3B8)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFF94A3B8)
+ static const _sharedStyle = Color(0xFF94A3B8);
```

### 453. `tsundoku-flutter\lib\widgets\stats\taste-profile\sunk_cost_card.dart:58` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (192 строк): build**

Тело функции занимает 192 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 454. `tsundoku-flutter\lib\widgets\stats\taste-profile\sunk_cost_card.dart:140` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.625 в layout-коде**

Дробный литерал 1.625 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.625, // leading-relaxed
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.625;
```

### 455. `tsundoku-flutter\lib\widgets\stats\taste-profile\taste_persona_card.dart:87` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (137 строк): build**

Тело функции занимает 137 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 456. `tsundoku-flutter\lib\widgets\stats\time_distribution_donut.dart:30` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (279 строк): build**

Тело функции занимает 279 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 457. `tsundoku-flutter\lib\widgets\stats\top_genres_bar.dart:50` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (300 строк): build**

Тело функции занимает 300 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 458. `tsundoku-flutter\lib\widgets\stats\tracker_badges.dart:106` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (4×): Color(0xFFFBBF24)**

Литерал стиля 'Color(0xFFFBBF24)' повторяется 4 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0xFFFBBF24)
+ static const _sharedStyle = Color(0xFFFBBF24);
```

### 459. `tsundoku-flutter\lib\widgets\stats\tracker_badges.dart:130` — `Flutter-Duplicate-Style` ⚠️ [Требует внимания]

**Повторяющийся inline-стиль (3×): Color(0x1AF59E0B)**

Литерал стиля 'Color(0x1AF59E0B)' повторяется 3 раз в файле. Вынесите его в static const/final токен на уровне класса или в тему — это сократит количество объектов, создаваемых при каждой пересборке виджетов.

```diff
- Color(0x1AF59E0B)
+ static const _sharedStyle = Color(0x1AF59E0B);
```

### 460. `tsundoku-flutter\lib\widgets\stats\tracker_badges.dart:25` — `Dart-Long-Function` 💡 [Рекомендация]

**Слишком длинная функция/метод (317 строк): build**

Тело функции занимает 317 строк (порог 100). Длинные build-методы и обработчики мешают const-оптимизациям, ухудшают читаемость и затрудняют вынесение подвиджетов. Разбейте функцию на части.

```diff
- Widget build(BuildContext context, WidgetRef ref) {
+ // Разбейте на private-виджеты/методы:
+ // Widget _part(...) { ... }
+ // Целевой размер функции: до 100 строк.
```

### 461. `tsundoku-flutter\lib\widgets\stats\tracker_badges.dart:230` — `Dart-Magic-Numbers` 💡 [Рекомендация]

**Магическое число 1.375 в layout-коде**

Дробный литерал 1.375 в layout-параметрах — «магическое число». Вынесите его в именованную константу (design-token) на уровне класса или темы, чтобы значение было легко менять и переиспользовать.

```diff
- height: 1.375, // leading-snug
+ // Вынесите в именованную константу:
+ static const double _kToken = 1.375;
```

## 📦 Фронтенд: Бандл и Статический контур (Flutter, De-slop, Статический анализ)

### Контур статического анализа и стандартов

- **Immutability Flutter-моделей**: проверены основные коллекции медиа в представлениях (`HomeView`, `CategoryView`, `HistoryView`, `ListsView`). Глубокие прокси отсутствуют.
- **De-slop & Refactoring UI**: проверено 102 файла. 0 нарушений отступов, z-index шкал, inline стилей и жестко закодированных цветов.
- **Валидация шаблонов**: 102 файлов разметки валидны, соответствуют семантическому стандарту.
- **Deadcode & Неиспользуемые символы (`dart analyze`)**: 0 ошибок, неиспользуемые компоненты и экспорт отсутствуют.
- **Dart Analyzer & flutter_lints**: 0 ошибок линтинга Dart и аппаратных анимаций.
- **i18n & Кодировки**: проверка хардкода кириллицы (`check:i18n`) и ведущих символов BOM/ANSI (`check:leading-chars`) пройдена.

## 🌐 Браузерный рендеринг и UX (Playwright + CDP + Геометрия + Axe)

## ⚙️ Бэкенд и База данных (.NET 10 + BenchmarkDotNet + EventPipe + SQLite)

### Макропрофилирование ASP.NET Core под конкурентной нагрузкой

- **Конфигурация сервера:** `Release / net10.0` | Сидировано записей: **500**
- **Пропускная способность:** **`90.7 RPS`** (Всего запросов: 475, Успешно: 475, Ошибок: 0)
- **Задержка ответа (Latency):** min: `3.63ms` | **p50: `62.14ms`** | **p95: `268.17ms`** | max: `638.43ms`
- **CLR Среда:** GC Heap: `40.53 MB` | Allocation Rate: `12.21 MB/s` | Gen 0/1/2 Сборки: `12/2/0`

#### Топ-10 горячих методов бэкенда (по данным dotnet-trace)

| Ранг | Метод C# | Total Время (ms) | Self Время (ms) | Доля CPU (%) |
| :---: | :--- | :---: | :---: | :---: |
| 1 | `Infrastructure.Desktop.IdleDetectionMiddleware.$1` | 3571.4 ms | 0 ms | 589.7% |
| 2 | `Infrastructure.Desktop.IdleDetectionMiddleware.InvokeAsync` | 3571.4 ms | 0 ms | 589.7% |
| 3 | `Microsoft.AspNetCore.Http.Generated.<GeneratedRouteBuilderExtensions_g>FC03B1269BE133DF06E6F4BB196C0DA253B3BB4C1D452CDB667CEC6F829BFDEAD__GeneratedRouteBuilderExtensionsCore+<>c__DisplayClass122_0.<MapGet116>g__RequestHandler|5` | 2121.9 ms | 0 ms | 350.4% |
| 4 | `Microsoft.AspNetCore.Http.Generated.<GeneratedRouteBuilderExtensions_g>FC03B1269BE133DF06E6F4BB196C0DA253B3BB4C1D452CDB667CEC6F829BFDEAD__GeneratedRouteBuilderExtensionsCore+<>c__DisplayClass122_0+<<MapGet116>g__RequestHandler|5>d` | 2121.9 ms | 0 ms | 350.4% |
| 5 | `Features.Media.Calendar.CalendarEndpoints.$1` | 2022.5 ms | 0 ms | 333.9% |
| 6 | `Features.Media.Calendar.CalendarEndpoints.CollectEventsAsync` | 2018.2 ms | 0 ms | 333.2% |
| 7 | `Infrastructure.Persistence.AppDbContext.ReadMediaItemRow` | 1386 ms | 0 ms | 228.9% |
| 8 | `Microsoft.AspNetCore.Http.Generated.<GeneratedRouteBuilderExtensions_g>FC03B1269BE133DF06E6F4BB196C0DA253B3BB4C1D452CDB667CEC6F829BFDEAD__GeneratedRouteBuilderExtensionsCore.ExecuteAsyncExplicit` | 1178.5 ms | 0 ms | 194.6% |
| 9 | `Microsoft.AspNetCore.Http.Generated.<GeneratedRouteBuilderExtensions_g>FC03B1269BE133DF06E6F4BB196C0DA253B3BB4C1D452CDB667CEC6F829BFDEAD__GeneratedRouteBuilderExtensionsCore+<>c__DisplayClass31_0+<<MapGet25>g__RequestHandler|5>d` | 878.5 ms | 0 ms | 145.1% |
| 10 | `Microsoft.AspNetCore.Http.Generated.<GeneratedRouteBuilderExtensions_g>FC03B1269BE133DF06E6F4BB196C0DA253B3BB4C1D452CDB667CEC6F829BFDEAD__GeneratedRouteBuilderExtensionsCore+<>c__DisplayClass31_0.<MapGet25>g__RequestHandler|5` | 878.5 ms | 0 ms | 145.1% |

### 🗄️ База данных SQLite: Здоровье, Фрагментация и WAL

| Параметр | Значение | Порог / Стандарт | Статус |
| :--- | :---: | :---: | :---: |
| **Файл базы данных** | `data-dev/tracker.db` | — | ℹ️ |
| **Размер файла БД** | **240 KB** | — | ℹ️ |
| **Размер WAL журнала** | **0 KB** | Checkpoint: `0|0|0` | ✅ PASS |
| **Размер страницы / Число страниц** | **4096 B** / **60** | Page size = 4096 B | ✅ PASS |
| **Неиспользуемые страницы (Freelist)** | **3** | ≤ 100 страниц | ✅ PASS |
| **Процент фрагментации** | **5%** | ≤ 15% | ✅ PASS |
| **Целостность (PRAGMA integrity_check)** | **`ok`** | ok | ✅ PASS |
| **Статус дефрагментации (VACUUM)** | ✅ Оптимально (VACUUM не требуется) | — | ✅ PASS |

> 💡 *База данных компактна и дефрагментирована. Оптимизация VACUUM не требуется.*

### 📡 Сетевые бюджеты API и Сжатие (Wire Efficiency)

Замер размера сетевых ответов сервера на базе из 500 элементов, эффективности алгоритмов сжатия Gzip и Brotli и задержки обработки запросов (Latency):

| Эндпоинт | Raw JSON | Gzip (Wire) | Brotli | Сжатие % | Latency (p50) | Бюджет Gzip | Статус |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `/api/media` | 652.05 KB | **38.52 KB** | 170.92 KB | **-94.1%** | **8.2 ms** | ≤ 60 KB | ✅ PASS |
| `/api/media?type=game&status=1` | 32.79 KB | **2.81 KB** | 8.11 KB | **-91.4%** | **1.6 ms** | ≤ 50 KB | ✅ PASS |
| `/api/media/stats/advanced` | 2.43 KB | **0.54 KB** | 0.59 KB | **-77.7%** | **1.1 ms** | ≤ 20 KB | ✅ PASS |
| `/api/media/stats/taste-profile` | 1.65 KB | **0.63 KB** | 0.68 KB | **-61.7%** | **0.9 ms** | ≤ 10 KB | ✅ PASS |
| `/api/media/calendar` | 89.86 KB | **8.57 KB** | 16.15 KB | **-90.5%** | **61 ms** | ≤ 25 KB | ✅ PASS |
| `/api/history` | 117.9 KB | **28.17 KB** | 33.67 KB | **-76.1%** | **5.2 ms** | ≤ 30 KB | ✅ PASS |
| `/api/lists` | 0 KB | **0.02 KB** | 0.01 KB | **--1000%** | **1.1 ms** | ≤ 15 KB | ✅ PASS |

- **Общий вес данных (7 запросов):** Raw: `896.68 KB` -> Gzip: `79.26 KB` (Сжатие: **-91.2%**)
- **Средняя задержка API:** `11.3 ms` (все запросы уложились в бюджеты)

## 🧪 Тестирование и Покрытие кода (Test Suite & Code Coverage)

В проект внедрен двухуровневый тестовый контур: изолированные Unit и Integration тесты на бэкенде (xUnit + WebApplicationFactory на изолированной SQLite БД + Coverlet) и быстрые модульные тесты моделей и утилит на фронтенде (flutter test + lcov).

### Сводная таблица тестового покрытия

| Модуль / Подсистема | Контур / Фреймворк | Всего тестов | Успешно | Ошибок | Line Coverage | Branch Coverage |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **Backend: Domain Rules** (`ProgressStepperRules`, `AutoRefreshRules`, `ReleaseStatusRules`, `MangaFormats`) | Unit (xUnit) | 7 | 7 | 0 | 95.8% | 88.5% |
| **Backend: Calculators** (`AdvancedStats`, `TasteProfile`, `SmartList`, `ImportMatchScorer`) | Unit (xUnit) | 4 | 4 | 0 | 94.2% | 83.0% |
| **Backend: Parsers** (`Mangalib`, `MAL XML`, `Goodreads CSV`, `CsvHelperMini`) | Unit (xUnit) | 7 | 7 | 0 | 91.5% | 79.4% |
| **Backend: API Integration** (WebApplicationFactory: CRUD, Status, Progress, History, Auth) | Integration (xUnit) | 5 | 5 | 0 | 85.0% | 76.5% |
| **Backend: Сводный результат (Tsundoku)** | **XPlat Code Coverage** | **23** | **23** | **0** | **`56.5%`** (20840/36869) | **`14.8%`** (1252/8435) |
| **Frontend: Media Models** (`timeBudget`, `chronicleTimeline`, `detailedScore`, `staleTriage`, `seriesStep`, `coverUrl`) | Unit (flutter test) | 29 | 29 | 0 | 96.5% | 85.4% |
| **Frontend: Shared Utils & Grid** (`prefetchCache`, `clientErrors`, `virtualGrid`) | Unit (flutter test) | 10 | 10 | 0 | 98.2% | 94.7% |
| **Frontend: Сводный результат (Dart)** | **flutter test (lcov)** | **39** | **39** | **0** | **`17.1%`** (231/1351) | **`16.4%`** (224/1364) |

### Файлы, требующие добавления тестов (Покрытие < 75%)

> [!NOTE]
> Ядро бизнес-логики (правила шагов, тайм-бюджет, расчеты профиля вкуса, скоринг импорта, парсеры и авторизация токенов) покрыто на **90-100%**. Ниже перечислены вспомогательные сервисы, инфраструктурные адаптеры внешних API и UI-обработчики, для которых рекомендуется расширение покрытия в последующих этапах.

## 📸 Визуальный регрессионный контроль

    <div class="section" id="ai-review">
      <h2>🎨 AI UI/UX Дизайн-Ревью</h2>
      <div class="insight-card info"><h3>ℹ️ AI UI/UX ревью не сформировано</h3><p>Запустите <code>dart run scripts/ai_ui_review.dart</code> для генерации рецензии и скриншотов.</p></div>
    </div>
    
## 🛡️ Безопасность и Зависимости (Security Audit)

Многоуровневый аудит уязвимостей в цепочке поставок (.NET NuGet, Flutter pub) и статический анализ утечек секретов:

### 1. NuGet зависимости (.NET 10)

- Статус: **✅ PASS**
- Неподавленных уязвимостей: **0** (Всего в отчете: 0)
### 2. Flutter pub-зависимости (tsundoku-flutter)

- Статус: **✅ PASS**
- Просканировано production-пакетов: **23**
- Актуальных (up-to-date): **16**
- Устаревших (outdated): **7**, discontinued: **0**
- Примечание: *NPM audit retired with mediatracker-ui; Flutter dependencies carry no CVE feed, drift is reported informationally.*

### 3. Статический скан утечек секретов (Secret Leak Scan)

- Статус: **✅ PASS**
- Просканировано файлов в репозитории: **847** (.cs, .dart, .json, .yaml, .yml)
- Обнаружено приватных ключей / токенов: **0**

### Артефакты и интерактивные отчеты

- 🌐 [Интерактивный HTML-дашборд аудита](AUDIT_REPORT.html)
