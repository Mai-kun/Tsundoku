import 'dart:convert';

import 'package:material_ui/material_ui.dart';

// Enum names are stable, untranslated identifiers in the v1 device record.
enum PaletteFamily {
  graphite,
  lightGreen,
  logisticOne,
  openprofile,
  qrafthive,
  raspberry,
  tiesen,
  catppuccin,
  fjord,
  sand,
  evergreen,
  monochrome,
}

enum CatFlavor { frappe, macchiato, mocha }

enum AccentSource { palette, custom, system }

enum SurfaceTreatment { neutral, tinted, deepBlack }

enum InterfaceDensity { compact, standard, comfortable }

enum MotionPreference { system, reduced }

/// Device intent. Effective colors, system signals and artwork stay ephemeral.
@immutable
class VisualPreferences {
  final ThemeMode brightness;
  final PaletteFamily palette;
  final CatFlavor flavor;
  final AccentSource accentSource;
  final Color customAccent;
  final SurfaceTreatment surface;
  final InterfaceDensity density;
  final MotionPreference motion;
  final bool artwork;

  const VisualPreferences({
    this.brightness = ThemeMode.dark,
    this.palette = PaletteFamily.graphite,
    this.flavor = CatFlavor.mocha,
    this.accentSource = AccentSource.palette,
    this.customAccent = const Color(0xFF087F88),
    this.surface = SurfaceTreatment.neutral,
    this.density = InterfaceDensity.compact,
    this.motion = MotionPreference.system,
    this.artwork = false,
  });

  VisualPreferences copyWith({
    ThemeMode? brightness,
    PaletteFamily? palette,
    CatFlavor? flavor,
    AccentSource? accentSource,
    Color? customAccent,
    SurfaceTreatment? surface,
    InterfaceDensity? density,
    MotionPreference? motion,
    bool? artwork,
  }) => VisualPreferences(
    brightness: brightness ?? this.brightness,
    palette: palette ?? this.palette,
    flavor: flavor ?? this.flavor,
    accentSource: accentSource ?? this.accentSource,
    customAccent: customAccent ?? this.customAccent,
    surface: surface ?? this.surface,
    density: density ?? this.density,
    motion: motion ?? this.motion,
    artwork: artwork ?? this.artwork,
  );

  static final _hex = RegExp(r'^#[a-fA-F0-9]{6}$');

  static Color? parseHex(Object? input) {
    if (input is! String || !_hex.hasMatch(input)) return null;
    return Color(0xFF000000 | int.parse(input.substring(1), radix: 16));
  }

  String get customHex {
    final rgb = customAccent.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  bool operator ==(Object other) =>
      other is VisualPreferences &&
      brightness == other.brightness &&
      palette == other.palette &&
      flavor == other.flavor &&
      accentSource == other.accentSource &&
      customAccent == other.customAccent &&
      surface == other.surface &&
      density == other.density &&
      motion == other.motion &&
      artwork == other.artwork;

  @override
  int get hashCode => Object.hash(
    brightness,
    palette,
    flavor,
    accentSource,
    customAccent,
    surface,
    density,
    motion,
    artwork,
  );
}

/// Holds unrecognized v1 fields outside UI state so editing a supported
/// preference doesn't erase settings written by a newer client.
class VisualPreferenceRecord {
  final VisualPreferences value;
  final bool replacementRequired;
  final Map<String, dynamic> _fields;

  const VisualPreferenceRecord._(
    this.value,
    this._fields, {
    this.replacementRequired = false,
  });

  const VisualPreferenceRecord.unsupported()
    : this._(const VisualPreferences(), const {}, replacementRequired: true);

  factory VisualPreferenceRecord.decode(String? raw) {
    const defaults = VisualPreferences();
    if (raw == null) return const VisualPreferenceRecord._(defaults, {});
    final Object? fields;
    try {
      fields = jsonDecode(raw);
    } on FormatException {
      return const VisualPreferenceRecord.unsupported();
    }
    if (fields is! Map<String, dynamic> ||
        fields['version'] is! int ||
        fields['version'] != 1) {
      return const VisualPreferenceRecord.unsupported();
    }

    final values = fields;
    T read<T extends Enum>(String key, List<T> choices, T fallback) => choices
        .firstWhere((v) => v.name == values[key], orElse: () => fallback);

    final accent = VisualPreferences.parseHex(fields['customAccent']);
    final source = read(
      'accentSource',
      AccentSource.values,
      defaults.accentSource,
    );
    final artwork = fields['artwork'];
    return VisualPreferenceRecord._(
      VisualPreferences(
        brightness: read('brightness', ThemeMode.values, defaults.brightness),
        palette: read('palette', PaletteFamily.values, defaults.palette),
        flavor: read('flavor', CatFlavor.values, defaults.flavor),
        accentSource: source == AccentSource.custom && accent == null
            ? AccentSource.palette
            : source,
        customAccent: accent ?? defaults.customAccent,
        surface: read('surface', SurfaceTreatment.values, defaults.surface),
        density: read('density', InterfaceDensity.values, defaults.density),
        motion: read('motion', MotionPreference.values, defaults.motion),
        artwork: artwork is bool ? artwork : defaults.artwork,
      ),
      fields,
    );
  }

  String encode(
    VisualPreferences next, {
    required bool replaceUnsupported,
    required bool reset,
  }) {
    if (replacementRequired && !replaceUnsupported) {
      throw StateError('Appearance replacement requires confirmation');
    }
    if (next.customAccent.a != 1) {
      throw StateError('Custom accents must be opaque');
    }

    // Retain unknown IDs only while their effective choice hasn't changed.
    String id<T extends Enum>(String key, T before, T after, List<T> choices) {
      final original = _fields[key];
      if (!reset &&
          before == after &&
          original is String &&
          !choices.any((v) => v.name == original)) {
        return original;
      }
      return after.name;
    }

    return jsonEncode({
      ..._fields,
      'version': 1,
      'brightness': id(
        'brightness',
        value.brightness,
        next.brightness,
        ThemeMode.values,
      ),
      'palette': id(
        'palette',
        value.palette,
        next.palette,
        PaletteFamily.values,
      ),
      'flavor': id('flavor', value.flavor, next.flavor, CatFlavor.values),
      'accentSource': id(
        'accentSource',
        value.accentSource,
        next.accentSource,
        AccentSource.values,
      ),
      'customAccent': next.customHex,
      'surface': id(
        'surface',
        value.surface,
        next.surface,
        SurfaceTreatment.values,
      ),
      'density': id(
        'density',
        value.density,
        next.density,
        InterfaceDensity.values,
      ),
      'motion': id(
        'motion',
        value.motion,
        next.motion,
        MotionPreference.values,
      ),
      'artwork': next.artwork,
    });
  }
}
