import 'dart:ui' show ColorSpace;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'oklab.dart';
import 'visual_preferences.dart';

part 'visual_recipes.dart';

/// The first 42 entries follow Design/roles.csv. Extra roles are appended
/// when resolving the immutable recipes, keeping the source tables intact.
@immutable
final class VisualRoles {
  const VisualRoles._(this._colors);

  final List<Color> _colors;

  Color get bg => _colors[0];
  Color get card => _colors[1];
  Color get pan => _colors[2];
  Color get side => _colors[3];
  Color get sidePick => _colors[4];
  Color get sideText => _colors[5];
  Color get sideMuted => _colors[6];
  Color get sideInk => _colors[7];
  Color get sideFocus => _colors[8];
  Color get text => _colors[9];
  Color get muted => _colors[10];
  Color get accent => _colors[11];
  Color get onAccent => _colors[12];
  Color get selected => _colors[13];
  Color get subtle => _colors[14];
  Color get subdued => _colors[15];
  Color get track => _colors[16];
  Color get header => _colors[17];
  Color get hover => _colors[18];
  Color get pressed => _colors[19];
  Color get link => _colors[20];
  Color get action => _colors[21];
  Color get edge => _colors[22];
  Color get ring => _colors[23];
  Color get line => _colors[24];
  Color get input => _colors[25];
  Color get disabled => _colors[26];
  Color get progress => _colors[27];
  Color get localProgress => _colors[28];
  Color get success => _colors[29];
  Color get warning => _colors[30];
  Color get error => _colors[31];
  Color get info => _colors[32];
  Color get local => _colors[33];
  Color get onLocal => _colors[34];
  Color get localEdge => _colors[35];
  Color get localHover => _colors[36];
  Color get c0 => _colors[37];
  Color get c1 => _colors[38];
  Color get c2 => _colors[39];
  Color get c3 => _colors[40];
  Color get c4 => _colors[41];

  Color get focusOverlay => _focusOverlay(ring);
  Color get icon => _colors.length > 42 ? _colors[42] : edge;
  Color get localIcon => _colors.length > 43 ? _colors[43] : localEdge;

  VisualRoles copyWith({
    Color? icon,
    Color? localIcon,
    Color? bg,
    Color? card,
    Color? pan,
    Color? side,
    Color? sidePick,
    Color? sideText,
    Color? sideMuted,
    Color? sideInk,
    Color? sideFocus,
    Color? text,
    Color? muted,
    Color? accent,
    Color? onAccent,
    Color? selected,
    Color? subtle,
    Color? subdued,
    Color? track,
    Color? header,
    Color? hover,
    Color? pressed,
    Color? link,
    Color? action,
    Color? edge,
    Color? ring,
    Color? line,
    Color? input,
    Color? disabled,
    Color? progress,
    Color? localProgress,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    Color? local,
    Color? onLocal,
    Color? localEdge,
    Color? localHover,
    Color? c0,
    Color? c1,
    Color? c2,
    Color? c3,
    Color? c4,
  }) => VisualRoles._([
    bg ?? this.bg,
    card ?? this.card,
    pan ?? this.pan,
    side ?? this.side,
    sidePick ?? this.sidePick,
    sideText ?? this.sideText,
    sideMuted ?? this.sideMuted,
    sideInk ?? this.sideInk,
    sideFocus ?? this.sideFocus,
    text ?? this.text,
    muted ?? this.muted,
    accent ?? this.accent,
    onAccent ?? this.onAccent,
    selected ?? this.selected,
    subtle ?? this.subtle,
    subdued ?? this.subdued,
    track ?? this.track,
    header ?? this.header,
    hover ?? this.hover,
    pressed ?? this.pressed,
    link ?? this.link,
    action ?? this.action,
    edge ?? this.edge,
    ring ?? this.ring,
    line ?? this.line,
    input ?? this.input,
    disabled ?? this.disabled,
    progress ?? this.progress,
    localProgress ?? this.localProgress,
    success ?? this.success,
    warning ?? this.warning,
    error ?? this.error,
    info ?? this.info,
    local ?? this.local,
    onLocal ?? this.onLocal,
    localEdge ?? this.localEdge,
    localHover ?? this.localHover,
    c0 ?? this.c0,
    c1 ?? this.c1,
    c2 ?? this.c2,
    c3 ?? this.c3,
    c4 ?? this.c4,
    icon ?? this.icon,
    localIcon ?? this.localIcon,
  ]);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VisualRoles && listEquals(_colors, other._colors);

  @override
  int get hashCode => Object.hashAll(_colors);

  VisualRoles lerp(VisualRoles other, double t) {
    if (t <= 0 || this == other) return this;
    if (t >= 1) return other;
    // Do not fade between opposite foreground and background polarities.
    if (onAccent != other.onAccent ||
        onLocal != other.onLocal ||
        (side.computeLuminance() < .18) !=
            (other.side.computeLuminance() < .18) ||
        (bg.computeLuminance() < .18) != (other.bg.computeLuminance() < .18)) {
      return t < 0.5 ? this : other;
    }
    return VisualRoles._([
      for (var i = 0; i < _colors.length; i++)
        Color.lerp(_colors[i], other._colors[i], t)!,
    ]);
  }

  // Cache only the finite set of constant recipes, never personal inputs.
  static final _palettes = Map<VisualRoles, VisualRoles>.identity();

  static VisualRoles resolve(
    VisualPreferences preferences,
    Brightness brightness, {
    Color? systemAccent,
    Color? artwork,
  }) {
    final recipe = _recipe(
      preferences.palette,
      brightness,
      preferences.surface,
      preferences.flavor,
    );
    final source = _opaque(switch (preferences.accentSource) {
      AccentSource.palette => null,
      AccentSource.system => systemAccent,
      AccentSource.custom => preferences.customAccent,
    });
    final global = source == null
        ? _palettes.putIfAbsent(
            recipe,
            () => recipe._withAccent(recipe.accent, brightness),
          )
        : recipe._withAccent(source, brightness);
    final detail = preferences.artwork ? _opaque(artwork) : null;
    return detail == null ? global : global._withArtwork(detail, brightness);
  }

  VisualRoles _withAccent(Color seed, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = _Accent(seed, dark);
    final wash = colors.wash;
    final pick = _mix(card, wash, dark ? .18 : .12);
    final tint = _mix(bg, wash, .07);
    final canvas = [bg, card, pan, subdued, pick, tint, header];
    final focus = _Backings(canvas).fit(colors.focus, 3);
    canvas.addAll(_focused(focus, pick, tint));
    final ink = _Backings(canvas);
    // LogisticOne can have dark navigation even in a light workspace.
    final darkSide = side.computeLuminance() < .28;
    final nav = darkSide == dark ? colors : _Accent(seed, darkSide);
    final navPick = _mix(side, nav.wash, darkSide ? .21 : .12);
    final navigation = _Backings([side, navPick]);
    final bars = _Backings([...canvas, track]);
    if (!ink.supports(4.5) || !navigation.supports(4.5) || !bars.supports(3)) {
      return copyWith();
    }
    final fill = _Fill(ink.fit(colors.fill, 3));
    final actionInk = ink.fit(colors.link, 4.5);
    final glyph = ink.fit(colors.icon, 3);
    final boundary = ink.fit(colors.edge, 3);
    final bar = bars.fit(colors.progress, 3);
    return copyWith(
      sidePick: navPick,
      sideInk: navigation.fit(nav.link, 4.5),
      sideFocus: navigation.fit(nav.focus, 3),
      text: ink.fit(text, 4.5),
      muted: ink.fit(muted, 4.5),
      accent: fill.seed,
      onAccent: fill.foreground,
      selected: pick,
      subtle: tint,
      hover: fill.state(.09),
      pressed: fill.state(.17),
      link: actionInk,
      action: actionInk,
      edge: boundary,
      ring: focus,
      icon: glyph,
      localIcon: glyph,
      // Start from the subtle divider and increase contrast only as needed.
      input: ink.fit(line, 3),
      disabled: ink.fit(disabled, 3),
      progress: bar,
      localProgress: bar,
      success: ink.fit(success, 4.5),
      warning: ink.fit(warning, 4.5),
      error: ink.fit(error, 4.5),
      info: ink.fit(info, 4.5),
      local: fill.seed,
      onLocal: fill.foreground,
      localEdge: boundary,
      localHover: fill.state(.10),
    );
  }

  List<Color> _focused(Color focus, Color selection, Color hoverSurface) => [
    for (final surface in [bg, card, pan, selection, hoverSurface])
      Color(Color.alphaBlend(_focusOverlay(focus), surface).toARGB32()),
  ];

  VisualRoles _withArtwork(Color seed, Brightness brightness) {
    final colors = _Accent(seed, brightness == Brightness.dark);
    final wash = colors.wash;
    // Drop header tint before compromising any global ink or focus role.
    var backing = card;
    for (final amount in const [.06, .03]) {
      final tint = _mix(card, wash, amount);
      final contrast = _Backings([tint]);
      if ([
            text,
            muted,
            link,
            success,
            warning,
            error,
            info,
          ].every((color) => contrast.passes(color, 4.5)) &&
          [
            accent,
            icon,
            input,
            disabled,
            ring,
            edge,
            progress,
          ].every((color) => contrast.passes(color, 3))) {
        backing = tint;
        break;
      }
    }
    final canvas = [
      bg,
      card,
      pan,
      subdued,
      selected,
      subtle,
      backing,
      ..._focused(ring, selected, subtle),
    ];
    final ink = _Backings(canvas);
    final bars = _Backings([...canvas, track]);
    if (!ink.supports(4.5) || !bars.supports(3)) return this;
    final fill = _Fill(ink.fit(colors.artwork, 3));
    return copyWith(
      header: backing,
      action: ink.fit(colors.link, 4.5),
      localIcon: ink.fit(colors.icon, 3),
      local: fill.seed,
      onLocal: fill.foreground,
      localEdge: ink.fit(colors.edge, 3),
      localHover: fill.state(.10),
      localProgress: bars.fit(colors.progress, 3),
    );
  }
}

/// Bound lightness separately from chroma before checking actual contrast.
/// Neutral seeds stay neutral. Use the same hue for all interaction states.
final class _Accent {
  _Accent(Color seed, this.dark) : lab = Oklab.fromArgb(seed.toARGB32());

  final Oklab lab;
  final bool dark;

  Color _tone(double low, double high, double chroma) {
    final l = lab.lightness.clamp(low, high).toDouble();
    return Color(Oklab(l, lab.a, lab.b).toArgb(maxChroma: chroma));
  }

  Color get fill => dark ? _tone(.65, .70, .082) : _tone(.44, .52, .095);
  Color get artwork => dark ? _tone(.64, .69, .075) : _tone(.45, .52, .085);
  Color get wash => dark ? _tone(.62, .68, .065) : _tone(.45, .53, .075);
  Color get link => dark ? _tone(.74, .82, .11) : _tone(.41, .50, .125);
  Color get icon => dark ? _tone(.67, .74, .07) : _tone(.46, .54, .08);
  Color get edge => dark ? _tone(.63, .69, .06) : _tone(.49, .56, .07);
  Color get focus => dark ? _tone(.73, .81, .13) : _tone(.43, .52, .145);
  Color get progress => dark ? _tone(.67, .72, .09) : _tone(.46, .54, .10);
}

Color _focusOverlay(Color ring) => ring.withValues(alpha: .12);

Color? _opaque(Color? color) {
  if (color == null ||
      color.a != 1 ||
      color.colorSpace != ColorSpace.sRGB ||
      ![color.r, color.g, color.b].every((v) => v >= 0 && v <= 1)) {
    return null;
  }
  return Color(color.toARGB32());
}

// Validate the exact opaque display bytes, including intermediate mixes.
Color _mix(Color base, Color tint, double amount) =>
    Color(Color.alphaBlend(tint.withValues(alpha: amount), base).toARGB32());

const _black = Color(0xff000000);
const _white = Color(0xffffffff);

class _Fill {
  _Fill(this.seed) : luminance = seed.computeLuminance();

  final Color seed;
  final double luminance;

  Color get foreground =>
      (luminance + .05) / .05 >= 1.05 / (luminance + .05) ? _black : _white;

  Color state(double amount) {
    // Move away from near-black and near-white to keep both states visible.
    final lift = luminance < .05 || (foreground == _black && luminance < .77);
    return _mix(seed, lift ? _white : _black, amount);
  }
}

/// One ink must either clear the lightest dark backing or the darkest light
/// backing. Navigation and main content are measured separately.
class _Backings {
  _Backings(List<Color> surfaces) {
    for (final surface in surfaces) {
      final value = surface.computeLuminance();
      if (value < _min) _min = value;
      if (value > _max) _max = value;
    }
  }

  double _min = 1;
  double _max = 0;

  bool supports(double floor) => passes(_white, floor) || passes(_black, floor);

  bool passes(Color color, double floor) {
    final value = color.computeLuminance();
    return (value + .05) / (_max + .05) >= floor ||
        (_min + .05) / (value + .05) >= floor;
  }

  Color fit(Color seed, double floor) {
    if (passes(seed, floor)) return seed;
    final pole = 1.05 / (_max + .05) > (_min + .05) / .05 ? _white : _black;
    assert(passes(pole, floor));
    var result = pole;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 14; i++) {
      final amount = (low + high) / 2;
      final trial = _mix(seed, pole, amount);
      if (passes(trial, floor)) {
        high = amount;
        result = trial;
      } else {
        low = amount;
      }
    }
    return result;
  }
}
