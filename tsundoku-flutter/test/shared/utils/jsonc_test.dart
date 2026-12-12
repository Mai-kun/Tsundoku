import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/utils/jsonc.dart';

/// Чистый JSONC-парсер: комментарии (// и /* */), висячие запятые и — самое
/// важное — `//` внутри строковых литералов (URL прокси) не должен удаляться.
void main() {
  group('parseJsonc', () {
    test('читает // и /* */ комментарии и висячие запятые', () {
      const raw = '''
      {
          // Настройки прокси
          "proxyUrl": "http://127.0.0.1:2080", // inline-комментарий
          /* многострочный
             комментарий */
          "proxyEnabled": true,
          "proxiedSources": [
              "anilist",
              "shikimori",
          ],
      }
      ''';

      final parsed = parseJsonc(raw) as Map<String, dynamic>;

      expect(
        parsed['proxyUrl'],
        'http://127.0.0.1:2080',
        reason: '// внутри строки URL не должен срезаться как комментарий',
      );
      expect(parsed['proxyEnabled'], isTrue);
      expect(parsed['proxiedSources'], [
        'anilist',
        'shikimori',
      ], reason: 'висячая запятая перед ] допустима');
    });

    test('escapes и кавычки внутри строк не ломают парсер', () {
      const raw = r'''
      {
          // путь с кавычками и бэкслешами
          "customPath": "D:\\Tsundoku \"data\"",
          "note": "комментарий // не срезан /* тоже */",
      }
      ''';

      final parsed = parseJsonc(raw) as Map<String, dynamic>;
      expect(parsed['customPath'], 'D:\\Tsundoku "data"');
      expect(parsed['note'], 'комментарий // не срезан /* тоже */');
    });

    test('висячая запятая перед } и вложенные секции', () {
      const raw = '''
      {
          "window": {
              "width": 1440,
              "height": 900,
              "isMaximized": false,
          },
          "importPresets": {
              "anilist": {
                  "mode": "profile",
                  "selectedLists": ["1", "2",],
              },
          },
      }
      ''';

      final parsed = parseJsonc(raw) as Map<String, dynamic>;
      final window = parsed['window'] as Map<String, dynamic>;
      expect(window['width'], 1440);
      final presets = parsed['importPresets'] as Map<String, dynamic>;
      final anilist = presets['anilist'] as Map<String, dynamic>;
      expect(anilist['selectedLists'], ['1', '2']);
    });

    test('некорректный JSON кидает FormatException', () {
      expect(() => parseJsonc('{ "a": }'), throwsFormatException);
    });

    test('stripJsoncSyntax: коммента между токенами не склеивает их', () {
      final stripped = stripJsoncSyntax('{/*c*/"a"/*c*/:/*c*/1}');
      // Комментарии убраны, между токенами остался разделитель:
      expect(stripped.contains('"a"'), isTrue);
      expect(stripped.contains('/*'), isFalse);
      // Разбор после зачистки обязан работать:
      expect(parseJsonc('{/*c*/"a"/*c*/:/*c*/1}'), {'a': 1});
    });

    test('полный settings.jsonc с русскими комментариями парсится', () {
      const raw = '''
      // Tsundoku — единый файл настроек.
      {
          "\$schema": "./settings.schema.json",
          // ─── Окно приложения ───
          "window": {
              "width": 1440,
              "height": 900,
              "closeBehavior": "ask",
          },
          // ─── Сеть и прокси ───
          "network": {
              "proxyEnabled": true,
              "proxyUrl": "socks5://127.0.0.1:2080",
          },
      }
      ''';

      final parsed = parseJsonc(raw) as Map<String, dynamic>;
      expect(parsed['\$schema'], './settings.schema.json');
      expect((parsed['network'] as Map)['proxyUrl'], 'socks5://127.0.0.1:2080');
    });
  });
}
