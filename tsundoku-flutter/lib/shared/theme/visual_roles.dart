import 'dart:ui' show ColorSpace;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'visual_preferences.dart';

part 'visual_recipes.dart';

/// The role order follows Design/roles.csv. Built-in recipes use constant
/// colors. Only explicit overrides need runtime contrast resolution.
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

  VisualRoles copyWith({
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
    final global = source == null || source == recipe.accent
        ? recipe
        : recipe._withAccent(source, brightness);
    final detail = preferences.artwork ? _opaque(artwork) : null;
    return detail == null ? global : global._withArtwork(detail);
  }

  VisualRoles _withAccent(Color seed, Brightness brightness) {
    final fill = _Fill(seed);
    final pick = _mix(card, seed, brightness == Brightness.dark ? .18 : .12);
    final tint = _mix(bg, seed, .07);
    final canvas = [bg, card, pan, subdued, pick, tint];
    final ink = _Backings(canvas);
    // LogisticOne can have dark navigation even in a light workspace.
    final navPick = _mix(side, seed, side.computeLuminance() < .28 ? .21 : .12);
    final navigation = _Backings([side, navPick]);
    final bars = _Backings([...canvas, track]);
    if (!ink.supports(4.5) || !navigation.supports(4.5) || !bars.supports(3)) {
      return this;
    }
    final actionInk = ink.fit(seed, 4.5);
    final boundary = ink.fit(seed, 3);
    final bar = bars.fit(seed, 3);
    return copyWith(
      sidePick: navPick,
      sideInk: navigation.fit(seed, 4.5),
      sideFocus: navigation.fit(seed, 3),
      text: ink.fit(text, 4.5),
      muted: ink.fit(muted, 4.5),
      accent: seed,
      onAccent: fill.foreground,
      selected: pick,
      subtle: tint,
      hover: fill.state(.09),
      pressed: fill.state(.17),
      link: actionInk,
      action: actionInk,
      edge: boundary,
      ring: boundary,
      input: ink.fit(input, 3),
      disabled: ink.fit(disabled, 3),
      progress: bar,
      localProgress: bar,
      success: ink.fit(success, 4.5),
      warning: ink.fit(warning, 4.5),
      error: ink.fit(error, 4.5),
      info: ink.fit(info, 4.5),
      local: seed,
      onLocal: fill.foreground,
      localEdge: boundary,
      localHover: fill.state(.10),
    );
  }

  VisualRoles _withArtwork(Color seed) {
    // Drop header tint before compromising any global ink or focus role.
    var backing = card;
    for (final amount in const [.06, .03]) {
      final tint = _mix(card, seed, amount);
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
    final canvas = [bg, card, pan, subdued, selected, subtle, backing];
    final ink = _Backings(canvas);
    final bars = _Backings([...canvas, track]);
    if (!ink.supports(4.5) || !bars.supports(3)) return this;
    final fill = _Fill(seed);
    return copyWith(
      header: backing,
      action: ink.fit(seed, 4.5),
      local: seed,
      onLocal: fill.foreground,
      localEdge: ink.fit(seed, 3),
      localHover: fill.state(.10),
      localProgress: bars.fit(seed, 3),
    );
  }
}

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
    Color(Color.lerp(base, tint, amount)!.toARGB32());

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
