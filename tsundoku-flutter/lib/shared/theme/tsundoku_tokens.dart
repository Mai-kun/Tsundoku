/// Semantic color tokens for surfaces, borders, copy, and accents. The theme
/// builder consumes these tokens so themes can be changed without touching
/// widgets.
library;

import 'package:material_ui/material_ui.dart';

import 'visual_preferences.dart';
import 'visual_roles.dart';

/// Accent, border, surface, and text colors for an import provider or source.
@immutable
class ImportSourceTheme {
  final Color accent;

  /// Dimmed accent for large buttons, currently used by MangaLib and
  /// SocialLib.
  final Color? accentDim;
  final Color border;
  final Color surface;
  final Color text;

  const ImportSourceTheme({
    required this.accent,
    required this.accentDim,
    required this.border,
    required this.surface,
    required this.text,
  });

  ImportSourceTheme lerpWith(ImportSourceTheme other, double t) =>
      ImportSourceTheme(
        accent: Color.lerp(accent, other.accent, t)!,
        accentDim: accentDim == null && other.accentDim == null
            ? null
            : Color.lerp(accentDim, other.accentDim, t),
        border: Color.lerp(border, other.border, t)!,
        surface: Color.lerp(surface, other.surface, t)!,
        text: Color.lerp(text, other.text, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is ImportSourceTheme &&
      other.accent == accent &&
      other.accentDim == accentDim &&
      other.border == border &&
      other.surface == surface &&
      other.text == text;

  @override
  int get hashCode => Object.hash(accent, accentDim, border, surface, text);
}

/// Brand colors for source badges in search and related titles.
@immutable
class BadgeSourceTheme {
  final Color color;
  final Color surface;
  final Color border;

  /// Optional color used by Shikimori.
  final Color? borderSubtle;
  final Color? text;

  const BadgeSourceTheme({
    required this.color,
    required this.surface,
    required this.border,
    required this.borderSubtle,
    required this.text,
  });

  BadgeSourceTheme lerpWith(BadgeSourceTheme other, double t) =>
      BadgeSourceTheme(
        color: Color.lerp(color, other.color, t)!,
        surface: Color.lerp(surface, other.surface, t)!,
        border: Color.lerp(border, other.border, t)!,
        borderSubtle: borderSubtle == null && other.borderSubtle == null
            ? null
            : Color.lerp(borderSubtle, other.borderSubtle, t),
        text: text == null && other.text == null
            ? null
            : Color.lerp(text, other.text, t),
      );

  @override
  bool operator ==(Object other) =>
      other is BadgeSourceTheme &&
      other.color == color &&
      other.surface == surface &&
      other.border == border &&
      other.borderSubtle == borderSubtle &&
      other.text == text;

  @override
  int get hashCode => Object.hash(color, surface, border, borderSubtle, text);
}

/// One resolved theme for both legacy controls and role-based components.
@immutable
class TsundokuTheme extends ThemeExtension<TsundokuTheme> {
  final VisualRoles roles;
  final VisualPreferences preferences;
  final Brightness brightness;
  final Color? systemAccent;
  final Color? artwork;

  TsundokuTheme._(
    this.preferences,
    this.brightness,
    this.roles,
    this.systemAccent,
    this.artwork,
  );

  factory TsundokuTheme.resolve(
    VisualPreferences prefs,
    Brightness brightness, {
    Color? systemAccent,
    Color? artwork,
  }) => TsundokuTheme._(
    prefs,
    brightness,
    VisualRoles.resolve(
      prefs,
      brightness,
      systemAccent: systemAccent,
      artwork: artwork,
    ),
    systemAccent,
    artwork,
  );

  // The legacy key also names existing golden fixtures.
  static final obsidian = TsundokuTheme.resolve(
    const VisualPreferences(),
    Brightness.dark,
  );
  static final _light = TsundokuTheme.resolve(
    const VisualPreferences(),
    Brightness.light,
  );
  static final themes = Map<String, TsundokuTheme>.unmodifiable({
    'obsidian': obsidian,
  });

  static TsundokuTheme of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<TsundokuTheme>() ??
        (theme.brightness == Brightness.dark ? obsidian : _light);
  }

  TsundokuTheme withArtwork(Color color) => preferences.artwork
      ? TsundokuTheme.resolve(
          preferences,
          brightness,
          systemAccent: systemAccent,
          artwork: color,
        )
      : this;

  @override
  TsundokuTheme copyWith({
    VisualPreferences? preferences,
    Brightness? brightness,
    VisualRoles? roles,
    Color? systemAccent,
    Color? artwork,
    bool clearSystemAccent = false,
    bool clearArtwork = false,
  }) {
    final prefs = preferences ?? this.preferences;
    final mode = brightness ?? this.brightness;
    final system = clearSystemAccent ? null : systemAccent ?? this.systemAccent;
    final art = clearArtwork ? null : artwork ?? this.artwork;
    if (roles != null) return TsundokuTheme._(prefs, mode, roles, system, art);
    if (prefs == this.preferences &&
        mode == this.brightness &&
        system == this.systemAccent &&
        art == this.artwork) {
      return this;
    }
    return TsundokuTheme.resolve(
      prefs,
      mode,
      systemAccent: system,
      artwork: art,
    );
  }

  @override
  TsundokuTheme lerp(covariant TsundokuTheme? other, double t) {
    if (other == null || t <= 0) return this;
    if (t >= 1) return other;
    final side = t < .5 ? this : other;
    if (brightness != other.brightness ||
        reducedMotion ||
        other.reducedMotion) {
      return side;
    }
    return side.copyWith(roles: roles.lerp(other.roles, t));
  }

  @override
  bool operator ==(Object other) =>
      other is TsundokuTheme &&
      preferences == other.preferences &&
      brightness == other.brightness &&
      roles == other.roles &&
      systemAccent == other.systemAccent &&
      artwork == other.artwork;
  @override
  int get hashCode =>
      Object.hash(preferences, brightness, roles, systemAccent, artwork);

  bool get reducedMotion => preferences.motion == MotionPreference.reduced;
  Duration motion(Duration normal) => reducedMotion ? Duration.zero : normal;
  double get controlHeight => switch (preferences.density) {
    InterfaceDensity.compact => 36,
    InterfaceDensity.standard => 40,
    InterfaceDensity.comfortable => 48,
  };
  double get gap => switch (preferences.density) {
    InterfaceDensity.compact => 8,
    InterfaceDensity.standard => 12,
    InterfaceDensity.comfortable => 16,
  };

  double get padding => switch (preferences.density) {
    InterfaceDensity.compact => Workspace.field,
    InterfaceDensity.standard => Workspace.inset,
    InterfaceDensity.comfortable => Workspace.group,
  };
  // Compact list rows already have room for a full pointer action.
  double get rowHeight => preferences.density == InterfaceDensity.compact
      ? controlHeight
      : controlHeight + Workspace.tight;
  double target(BuildContext context) => switch (Theme.of(context).platform) {
    TargetPlatform.iOS ||
    TargetPlatform.android ||
    TargetPlatform.fuchsia => Workspace.touch,
    _ => controlHeight,
  };
  Color get bgCanvas => roles.bg;
  Color get bgSurface => roles.card;
  Color get bgCard => roles.card;
  Color get bgElevated => roles.pan;
  Color get bgOverlay => roles.pan;
  Color get bgHover => roles.subdued;
  Color get bgActive => roles.selected;
  Color get borderSubtle => roles.line;
  Color get borderStrong => roles.input;
  Color get textPrimary => roles.text;
  Color get textSecondary => roles.muted;
  Color get textMuted => roles.muted;
  Color get accent => roles.accent;
  Color get accentHover => roles.hover;
  Color get accentSoft => roles.link;
  Color get accentBright => roles.accent;
  Color get accentBrightHover => roles.hover;
  Color get danger => roles.error;
  Color get dangerHover => roles.error;
  Color get dangerSoft => roles.subtle;
  Color get dangerText => roles.error;
  Color get success => roles.success;
  Color get warning => roles.warning;
  Color get warningText => roles.warning;
  Color get chartIndigo => roles.c0;
  Color get chartCyan => roles.c2;
  Color get chartBlue => roles.c0;
  Color get chartViolet => roles.c3;
  Color get chartPurple => roles.c4;
  Color get chartAmber => roles.c1;
  Color get chartOrange => roles.c1;
  Color get chartYellow => roles.c4;
  Color get chartLime => roles.c2;
  Color get chartGreen => roles.c2;
  Color get chartEmerald => roles.c2;
  Color get chartRose => roles.c3;
  Color get chartPink => roles.c3;

  Color get borderHover => roles.input;

  // Provider identity is decorative. Badge labels need a readable tone even
  // on a light panel or in the independently colored navigation area.
  Color _ink(Color? preferred, Color tint) {
    if (preferred == null) return roles.text;
    final a = preferred.computeLuminance() + .05;
    for (final base in [roles.card, roles.bg, roles.pan]) {
      final b = Color.alphaBlend(tint, base).computeLuminance() + .05;
      if (a / b < 4.5 && b / a < 4.5) return roles.text;
    }
    return preferred;
  }

  ImportSourceTheme _import(ImportSourceTheme brand) => ImportSourceTheme(
    accent: brand.accent,
    accentDim: brand.accentDim,
    border: brand.border,
    surface: brand.surface,
    text: _ink(brand.text, brand.surface),
  );
  BadgeSourceTheme _badge(BadgeSourceTheme brand) => BadgeSourceTheme(
    color: brand.color,
    border: brand.border,
    borderSubtle: brand.borderSubtle,
    surface: brand.surface,
    text: _ink(brand.text ?? brand.color, brand.surface),
  );

  late final importCustom = ImportSourceTheme(
    accent: accent,
    accentDim: null,
    border: roles.edge,
    surface: roles.subtle,
    text: roles.link,
  );
  Color get badgeMalText => roles.info;
  late final importMangalib = _import(
    const ImportSourceTheme(
      accent: Color(0xFFE87D0D),
      accentDim: Color.fromRGBO(232, 125, 13, 0.75),
      border: Color.fromRGBO(232, 125, 13, 0.25),
      surface: Color.fromRGBO(232, 125, 13, 0.08),
      text: Color(0xFFFFA048),
    ),
  );
  late final importSociallib = _import(
    const ImportSourceTheme(
      accent: Color(0xFFE87D0D),
      accentDim: Color.fromRGBO(232, 125, 13, 0.75),
      border: Color.fromRGBO(232, 125, 13, 0.25),
      surface: Color.fromRGBO(232, 125, 13, 0.08),
      text: Color(0xFFFFA048),
    ),
  );
  late final importTmdb = _import(
    const ImportSourceTheme(
      accent: Color(0xFF90CEA1),
      accentDim: null,
      border: Color.fromRGBO(144, 206, 161, 0.2),
      surface: Color.fromRGBO(144, 206, 161, 0.05),
      text: Color(0xFFBBF7D0),
    ),
  );
  late final importRawg = _import(
    const ImportSourceTheme(
      accent: Color(0xFFF87171),
      accentDim: null,
      border: Color.fromRGBO(248, 113, 113, 0.2),
      surface: Color.fromRGBO(248, 113, 113, 0.05),
      text: Color(0xFFFCA5A5),
    ),
  );
  late final importSimkl = _import(
    const ImportSourceTheme(
      accent: Color(0xFF94B447),
      accentDim: null,
      border: Color.fromRGBO(148, 180, 71, 0.22),
      surface: Color.fromRGBO(148, 180, 71, 0.06),
      text: Color(0xFFC8DC8F),
    ),
  );
  late final importKinopoisk = _import(
    const ImportSourceTheme(
      accent: Color(0xFFC79438),
      accentDim: null,
      border: Color.fromRGBO(199, 148, 56, 0.22),
      surface: Color.fromRGBO(199, 148, 56, 0.06),
      text: Color(0xFFFCD34D),
    ),
  );
  late final importImdb = _import(
    const ImportSourceTheme(
      accent: Color(0xFFCFA63E),
      accentDim: null,
      border: Color.fromRGBO(207, 166, 62, 0.22),
      surface: Color.fromRGBO(207, 166, 62, 0.06),
      text: Color(0xFFFDE68A),
    ),
  );
  late final importKitsu = _import(
    const ImportSourceTheme(
      accent: Color(0xFFE0646C),
      accentDim: null,
      border: Color.fromRGBO(224, 100, 108, 0.22),
      surface: Color.fromRGBO(224, 100, 108, 0.06),
      text: Color(0xFFFDA4AF),
    ),
  );
  late final importMangadex = _import(
    const ImportSourceTheme(
      accent: Color(0xFFC9603F),
      accentDim: null,
      border: Color.fromRGBO(201, 96, 63, 0.22),
      surface: Color.fromRGBO(201, 96, 63, 0.06),
      text: Color(0xFFE8A28C),
    ),
  );
  late final importMangaupdates = _import(
    const ImportSourceTheme(
      accent: Color(0xFFA78BFA),
      accentDim: null,
      border: Color.fromRGBO(167, 139, 250, 0.2),
      surface: Color.fromRGBO(167, 139, 250, 0.05),
      text: Color(0xFFC4B5FD),
    ),
  );
  late final importOpenlibrary = _import(
    const ImportSourceTheme(
      accent: Color(0xFFD6A858),
      accentDim: null,
      border: Color.fromRGBO(214, 168, 88, 0.2),
      surface: Color.fromRGBO(214, 168, 88, 0.05),
      text: Color(0xFFFDE68A),
    ),
  );
  late final importLetterboxd = _import(
    const ImportSourceTheme(
      accent: Color(0xFF228B57),
      accentDim: null,
      border: Color.fromRGBO(34, 139, 87, 0.25),
      surface: Color.fromRGBO(34, 139, 87, 0.08),
      text: Color(0xFF72D59E),
    ),
  );
  late final importGoodreads = _import(
    const ImportSourceTheme(
      accent: Color(0xFFD6A858),
      accentDim: null,
      border: Color.fromRGBO(214, 168, 88, 0.2),
      surface: Color.fromRGBO(214, 168, 88, 0.05),
      text: Color(0xFFFDE68A),
    ),
  );
  late final importSteam = _import(
    const ImportSourceTheme(
      accent: Color(0xFF66C0F4),
      accentDim: null,
      border: Color.fromRGBO(102, 192, 244, 0.2),
      surface: Color.fromRGBO(102, 192, 244, 0.05),
      text: Color(0xFFBAE6FD),
    ),
  );
  late final importAnilist = _import(
    const ImportSourceTheme(
      accent: Color(0xFF3D8FC9),
      accentDim: null,
      border: Color.fromRGBO(61, 143, 201, 0.22),
      surface: Color.fromRGBO(61, 143, 201, 0.06),
      text: Color(0xFF7DD3FC),
    ),
  );
  late final importShikimori = _import(
    const ImportSourceTheme(
      accent: Color(0xFF688CE4),
      accentDim: null,
      border: Color.fromRGBO(104, 140, 228, 0.2),
      surface: Color.fromRGBO(104, 140, 228, 0.05),
      text: Color(0xFFC7D2FE),
    ),
  );
  late final importAnixart = _import(
    const ImportSourceTheme(
      accent: Color(0xFF9A68D0),
      accentDim: null,
      border: Color.fromRGBO(154, 104, 208, 0.25),
      surface: Color.fromRGBO(154, 104, 208, 0.08),
      text: Color(0xFFC9A8EC),
    ),
  );
  late final badgeAnilist = _badge(
    const BadgeSourceTheme(
      color: Color(0xFF02A9FF),
      surface: Color.fromRGBO(2, 169, 255, 0.15),
      border: Color.fromRGBO(2, 169, 255, 0.3),
      borderSubtle: null,
      text: null,
    ),
  );
  late final badgeSociallib = _badge(
    const BadgeSourceTheme(
      color: Color(0xFFEC4899),
      surface: Color.fromRGBO(236, 72, 153, 0.15),
      border: Color.fromRGBO(236, 72, 153, 0.3),
      borderSubtle: null,
      text: Color(0xFFF472B6),
    ),
  );
  late final badgeShikimori = _badge(
    const BadgeSourceTheme(
      color: Color(0xFF2E51A2),
      surface: Color.fromRGBO(46, 81, 162, 0.2),
      border: Color.fromRGBO(46, 81, 162, 0.4),
      borderSubtle: Color.fromRGBO(46, 81, 162, 0.3),
      text: Color(0xFF688CE4),
    ),
  );
  late final badgeMangadex = _badge(
    const BadgeSourceTheme(
      color: Color(0xFFFF6740),
      surface: Color.fromRGBO(255, 103, 64, 0.15),
      border: Color.fromRGBO(255, 103, 64, 0.3),
      borderSubtle: null,
      text: null,
    ),
  );
  late final badgeMangaupdates = _badge(
    const BadgeSourceTheme(
      color: Color(0xFF3B82F6),
      surface: Color.fromRGBO(59, 130, 246, 0.2),
      border: Color.fromRGBO(59, 130, 246, 0.3),
      borderSubtle: null,
      text: null,
    ),
  );
  late final badgeTmdb = _badge(
    const BadgeSourceTheme(
      color: Color(0xFF01B4E4),
      surface: Color.fromRGBO(1, 180, 228, 0.15),
      border: Color.fromRGBO(1, 180, 228, 0.3),
      borderSubtle: null,
      text: null,
    ),
  );
  late final badgeKitsu = _badge(
    const BadgeSourceTheme(
      color: Color(0xFFFD755C),
      surface: Color.fromRGBO(253, 117, 92, 0.15),
      border: Color.fromRGBO(253, 117, 92, 0.3),
      borderSubtle: null,
      text: Color(0xFFFB923C),
    ),
  );
  late final badgeIgdb = _badge(
    const BadgeSourceTheme(
      color: Color(0xFF9146FF),
      surface: Color.fromRGBO(145, 70, 255, 0.2),
      border: Color.fromRGBO(145, 70, 255, 0.4),
      borderSubtle: null,
      text: Color(0xFFA855F7),
    ),
  );

  /// Provider colors for import and source cards.
  ImportSourceTheme sourceTheme(String sourceId) {
    switch (sourceId.toLowerCase().trim()) {
      case 'anilist':
        return importAnilist;
      case 'mangalib':
        return importMangalib;
      case 'sociallib':
        return importSociallib;
      case 'mal':
      case 'myanimelist':
        return importShikimori;
      case 'shikimori':
        return importShikimori;
      case 'letterboxd':
        return importLetterboxd;
      case 'goodreads':
      case 'livelib':
        return importGoodreads;
      case 'steam':
        return importSteam;
      case 'anixart':
        return importAnixart;
      case 'custom':
        return importCustom;
      case 'tmdb':
        return importTmdb;
      case 'imdb':
        return importImdb;
      case 'rawg':
        return importRawg;
      case 'simkl':
        return importSimkl;
      case 'kinopoisk':
        return importKinopoisk;
      case 'kitsu':
        return importKitsu;
      case 'mangadex':
        return importMangadex;
      case 'mangaupdates':
        return importMangaupdates;
      case 'openlibrary':
      case 'googlebooks':
        return importOpenlibrary;
      default:
        return ImportSourceTheme(
          accent: accent,
          accentDim: null,
          border: borderSubtle,
          surface: bgCard,
          text: textPrimary,
        );
    }
  }
}

/// Shared keylines and optical metrics. Use available content width, not
/// the physical display. Touch targets stay independent of visual density.
abstract final class Workspace {
  static const double micro = 2,
      tight = 4,
      related = 8,
      field = 12,
      inset = 16,
      group = 24,
      section = 32,
      touch = 48,
      spacious = 64;
  static const double radius = 8,
      panelRadius = 12,
      iconSmall = 16,
      iconField = 18,
      icon = 20,
      iconLarge = 24,
      hairline = 1,
      focusWidth = 2;
  static const double desktop = 1024, wide = 1440;
  static double margin(double width) => width < desktop
      ? inset
      : width < wide
      ? group
      : section;
  static const quick = Duration(milliseconds: 120);
  static const settle = Duration(milliseconds: 180);
  static const curve = Curves.easeOutCubic;
}
