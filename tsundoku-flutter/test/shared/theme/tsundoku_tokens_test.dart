import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';

void main() {
  Color rgb(int r, int g, int b, [double a = 1.0]) =>
      Color.fromRGBO(r, g, b, a);

  group('Graphite dark defaults', () {
    final t = TsundokuTheme.obsidian;
    test('compatibility roles expose the resolved Graphite colors', () {
      expect(t.bgCanvas, rgb(17, 19, 21));
      expect(t.bgCard, rgb(27, 30, 33));
      expect(t.bgOverlay, rgb(36, 40, 44));
      expect(t.textPrimary, rgb(242, 244, 246));
      expect(t.accent, rgb(91, 175, 171));
      expect(t.roles.onAccent, rgb(0, 0, 0));
      expect(t.danger, t.roles.error);
      expect(t.chartBlue, t.roles.c0);
      expect({
        t.roles.c0,
        t.roles.c1,
        t.roles.c2,
        t.roles.c3,
        t.roles.c4,
      }, hasLength(5));
    });
    test('import source themes (18 источников)', () {
      // MangaLib / SocialLib (Matte terracotta / Orange) — единственные с accentDim.
      expect(t.importMangalib.accent, rgb(232, 125, 13)); // #e87d0d
      expect(t.importMangalib.accentDim, rgb(232, 125, 13, 0.75));
      expect(t.importMangalib.border, rgb(232, 125, 13, 0.25));
      expect(t.importMangalib.surface, rgb(232, 125, 13, 0.08));
      expect(t.importMangalib.text, const Color(0xFFFFA048)); // #ffa048
      expect(t.importSociallib, t.importMangalib);

      expect(t.importTmdb.accent, rgb(144, 206, 161)); // #90cea1
      expect(t.importTmdb.accentDim, isNull);
      expect(t.importTmdb.text, rgb(187, 247, 208)); // #bbf7d0

      expect(t.importRawg.accent, rgb(248, 113, 113)); // #f87171
      expect(t.importRawg.text, rgb(252, 165, 165)); // #fca5a5
      expect(t.importSimkl.accent, rgb(148, 180, 71)); // #94b447
      expect(t.importKinopoisk.accent, rgb(199, 148, 56)); // #c79438
      expect(t.importImdb.accent, rgb(207, 166, 62)); // #cfa63e
      expect(t.importKitsu.accent, rgb(224, 100, 108)); // #e0646c
      expect(t.importMangadex.accent, rgb(201, 96, 63)); // #c9603f
      expect(t.importMangaupdates.accent, rgb(167, 139, 250)); // #a78bfa
      expect(t.importOpenlibrary.accent, rgb(214, 168, 88)); // #d6a858
      expect(t.importLetterboxd.accent, rgb(34, 139, 87)); // #228b57
      expect(t.importLetterboxd.border, rgb(34, 139, 87, 0.25));
      expect(t.importGoodreads.accent, rgb(214, 168, 88));
      expect(t.importSteam.accent, rgb(102, 192, 244)); // #66c0f4
      expect(t.importAnilist.accent, rgb(61, 143, 201)); // #3d8fc9
      expect(t.importAnilist.text, rgb(125, 211, 252)); // #7dd3fc
      expect(t.importShikimori.accent, rgb(104, 140, 228)); // #688ce4
      expect(t.importCustom.accent, t.roles.accent);
      expect(t.importCustom.surface, t.roles.subtle);
      expect(t.importAnixart.accent, rgb(154, 104, 208)); // #9a68d0
      expect(t.importAnixart.border, rgb(154, 104, 208, 0.25));
    });

    test('badge palette (брендовые оттенки бейджей)', () {
      expect(t.badgeAnilist.color, rgb(2, 169, 255)); // #02a9ff
      expect(t.badgeAnilist.surface, rgb(2, 169, 255, 0.15));
      expect(t.badgeAnilist.border, rgb(2, 169, 255, 0.3));

      expect(t.badgeSociallib.color, rgb(236, 72, 153)); // #ec4899
      expect(t.badgeSociallib.text, isNotNull);

      expect(t.badgeShikimori.color, rgb(46, 81, 162)); // #2e51a2
      expect(t.badgeShikimori.borderSubtle, rgb(46, 81, 162, 0.3));
      expect(t.badgeShikimori.text, isNotNull);
      expect(t.badgeMalText, isNotNull);

      expect(t.badgeMangadex.color, rgb(255, 103, 64)); // #ff6740
      expect(t.badgeMangaupdates.color, rgb(59, 130, 246)); // #3b82f6
      expect(t.badgeTmdb.color, rgb(1, 180, 228)); // #01b4e4
      expect(t.badgeKitsu.color, rgb(253, 117, 92)); // #fd755c
      expect(t.badgeKitsu.text, isNotNull);
      expect(t.badgeIgdb.color, rgb(145, 70, 255)); // #9146ff
      expect(t.badgeIgdb.text, isNotNull);
    });
  });

  group('ThemeExtension механика', () {
    test('lerp(0) → this, lerp(1) → other, lerp(0.5) — середина', () {
      final a = TsundokuTheme.obsidian;

      final other = a.copyWith(
        preferences: const VisualPreferences(
          palette: PaletteFamily.sand,
          surface: SurfaceTreatment.tinted,
        ),
      );
      expect(a.lerp(other, 0), a);
      expect(a.lerp(other, 1), other);
      expect(
        a.lerp(other, .5).bgCanvas,
        Color.lerp(a.bgCanvas, other.bgCanvas, .5),
      );
      final light = a.copyWith(brightness: Brightness.light);
      expect(a.lerp(light, .5), light);
      expect(a.withArtwork(Colors.red), same(a));
      expect(
        a
            .copyWith(preferences: const VisualPreferences(artwork: true))
            .withArtwork(Colors.red)
            .copyWith(clearArtwork: true)
            .artwork,
        isNull,
      );
    });

    test('== и hashCode: одна тема равна самой себе', () {
      final a = TsundokuTheme.obsidian;
      final same = TsundokuTheme.themes['obsidian'];
      expect(a, same);
      expect(a.hashCode, same.hashCode);
    });

    test('themes содержит obsidian (аналог [data-theme])', () {
      expect(TsundokuTheme.themes.keys, contains('obsidian'));
    });

    test('copyWith без замен — копия (контракт SDK)', () {
      expect(TsundokuTheme.obsidian.copyWith(), TsundokuTheme.obsidian);
    });

    test('ImportSourceTheme lerp и ==', () {
      final black = const ImportSourceTheme(
        accent: Color(0xFF000000),
        accentDim: null,
        border: Color(0x00000000),
        surface: Color(0x00000000),
        text: Color(0xFF000000),
      );
      final mid = TsundokuTheme.obsidian.importTmdb.lerpWith(black, 0.5);
      // #90cea1 ↔ #000000: половина ≈ (72, 103, 80.5).
      bool channelClose(Color a, Color b) =>
          (a.r - b.r).abs() * 255 <= 1 &&
          (a.g - b.g).abs() * 255 <= 1 &&
          (a.b - b.b).abs() * 255 <= 1;
      expect(channelClose(mid.accent, rgb(72, 103, 80)), isTrue);
      expect(mid.accentDim, isNull); // null ↔ null остаётся null.
      expect(
        TsundokuTheme.obsidian.importTmdb == TsundokuTheme.obsidian.importTmdb,
        isTrue,
      );
    });

    test('BadgeSourceTheme lerp сохраняет nullable borderSubtle/text', () {
      final mid = TsundokuTheme.obsidian.badgeShikimori.lerpWith(
        TsundokuTheme.obsidian.badgeShikimori,
        0.5,
      );
      expect(
        mid.borderSubtle,
        TsundokuTheme.obsidian.badgeShikimori.borderSubtle,
      );
      expect(mid.text, TsundokuTheme.obsidian.badgeShikimori.text);
    });
  });
}
