import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/oklab.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/theme/visual_roles.dart';

const _custom = [
  0xffff0000,
  0xff0000ff,
  0xffff00ff,
  0xff000000,
  0xffffffff,
  0xffffff00,
  0xff777777,
  0xff473bb8,
  0xffff0044,
  0xff00ff00,
  0xff000066,
  0xff00ffff,
  0xfffceeb0,
  0xff91868d,
  0xffff8100,
];
const _artwork = [
  0xff46796b,
  0xff8d271d,
  0xffa0865a,
  0xff803f38,
  0xffd0bb97,
  0xff408ece,
  0xffc0784e,
];

void main() {
  test('all 66 recipes and 22 stress inputs satisfy 256 contrast pairs', () {
    var pairs = 0;
    for (final (prefs, mode) in _recipes()) {
      final label = '${prefs.palette} ${prefs.flavor} ${prefs.surface} $mode';
      final base = VisualRoles.resolve(prefs, mode);
      pairs += _verify(base, label);
      expect(base.copyWith(), base);
      expect(base.copyWith().hashCode, base.hashCode);
      for (final seed in _custom) {
        final custom = prefs.copyWith(
          accentSource: AccentSource.custom,
          customAccent: Color(seed),
        );
        final colors = VisualRoles.resolve(custom, mode);
        pairs += _verify(colors, '$label custom ${Color(seed)}');
        expect(custom.customAccent, Color(seed));
        expect(
          VisualRoles.resolve(
            prefs.copyWith(accentSource: AccentSource.system),
            mode,
            systemAccent: Color(seed),
          ),
          colors,
        );
        expect({colors.accent, colors.hover, colors.pressed}, hasLength(3));
        expect(colors.c0, base.c0);
      }
      for (final seed in _artwork) {
        final detail = VisualRoles.resolve(
          prefs.copyWith(artwork: true),
          mode,
          artwork: Color(seed),
        );
        pairs += _verify(detail, '$label artwork ${Color(seed)}');
        expect(
          TsundokuTheme.resolve(
            prefs.copyWith(artwork: true),
            mode,
            artwork: Color(seed),
          ).artwork,
          Color(seed),
        );
        expect(
          detail,
          base.copyWith(
            header: detail.header,
            action: detail.action,
            local: detail.local,
            localIcon: detail.localIcon,
            onLocal: detail.onLocal,
            localEdge: detail.localEdge,
            localHover: detail.localHover,
            localProgress: detail.localProgress,
          ),
        );
      }
    }
    expect(pairs, 66 * 23 * 256);
  });

  test('extreme accents preserve hue and apply independent role limits', () {
    for (final (prefs, mode) in _recipes()) {
      final dark = mode == Brightness.dark;
      for (final seed in _custom) {
        final color = Color(seed);
        final theme = TsundokuTheme.resolve(
          prefs.copyWith(
            accentSource: AccentSource.custom,
            customAccent: color,
            artwork: true,
          ),
          mode,
          artwork: color,
        );
        final r = theme.roles;
        expect(theme.preferences.customAccent, color);
        final source = Oklab.fromArgb(seed);
        for (final (role, cap) in [
          (r.accent, dark ? .082 : .095),
          (r.progress, dark ? .09 : .10),
          (r.local, dark ? .075 : .085),
          (r.icon, dark ? .07 : .08),
          (r.edge, dark ? .06 : .07),
          (r.ring, dark ? .13 : .145),
        ]) {
          final lab = Oklab.fromArgb(role.toARGB32());
          // Allow a single channel step of quantization in the measured cap.
          expect(lab.chroma, lessThanOrEqualTo(cap + .004));
          if (source.chroma > .10) {
            final dot = source.a * lab.a + source.b * lab.b;
            expect(dot, greaterThan(.95 * source.chroma * lab.chroma));
          } else if (source.chroma < .001) {
            expect(lab.chroma, lessThan(.001));
          }
        }
        expect(r.selected, isNot(r.card));
        expect(r.sidePick, isNot(r.side));
        expect({r.success, r.warning, r.error}, hasLength(3));
        _verify(r, '$mode ${prefs.palette} $color plus artwork');
      }
    }
  });

  test('paired families, light fallback and independent navigation colors', () {
    const defaults = VisualPreferences();
    final dark = VisualRoles.resolve(defaults, Brightness.dark);
    final light = VisualRoles.resolve(defaults, Brightness.light);
    expect(dark.accent, const Color(0xff5bafab));
    expect(light.accent, const Color(0xff006d72));
    expect(dark.lerp(light, .25), dark);
    expect(dark.lerp(light, .75), light);
    final black = defaults.copyWith(surface: SurfaceTreatment.deepBlack);
    expect(VisualRoles.resolve(black, Brightness.light), light);
    expect(
      VisualRoles.resolve(black, Brightness.dark).bg,
      const Color(0xff000000),
    );
    final tinted = defaults.copyWith(surface: SurfaceTreatment.tinted);
    final navy = VisualRoles.resolve(
      tinted.copyWith(palette: PaletteFamily.logisticOne),
      Brightness.light,
    );
    expect(navy.side, const Color(0xff001b3c));
    expect(navy.sideText, const Color(0xfff4f5fc));
    for (final flavor in CatFlavor.values) {
      final cat = tinted.copyWith(
        palette: PaletteFamily.catppuccin,
        flavor: flavor,
      );
      expect(
        VisualRoles.resolve(cat, Brightness.light).bg,
        const Color(0xffeff1f5),
      );
      expect(VisualRoles.resolve(cat, Brightness.dark).bg, switch (flavor) {
        CatFlavor.frappe => const Color(0xff303446),
        CatFlavor.macchiato => const Color(0xff24273a),
        CatFlavor.mocha => const Color(0xff1e1e2e),
      });
    }
  });

  test('unavailable or invalid sources keep the selected palette', () {
    const prefs = VisualPreferences(palette: PaletteFamily.raspberry);
    final base = VisualRoles.resolve(prefs, Brightness.light);
    final system = prefs.copyWith(accentSource: AccentSource.system);
    const color = Color(0xff473bb8);
    const invalid = Color(0x80473bb8);
    expect(VisualRoles.resolve(system, Brightness.light), base);
    expect(
      VisualRoles.resolve(system, Brightness.light, systemAccent: invalid),
      base,
    );
    expect(VisualRoles.resolve(prefs, Brightness.light, artwork: color), base);
    final custom = prefs.copyWith(
      accentSource: AccentSource.custom,
      customAccent: color,
      artwork: true,
    );
    final overridden = VisualRoles.resolve(
      system,
      Brightness.light,
      systemAccent: color,
    );
    expect(
      VisualRoles.resolve(custom, Brightness.light, artwork: invalid),
      overridden,
    );
    final detail = VisualRoles.resolve(
      custom,
      Brightness.light,
      artwork: const Color(0xff00ffff),
    );
    expect(detail.accent, overridden.accent);
    expect(detail.ring, overridden.ring);
    expect(detail.local, isNot(const Color(0xff00ffff)));
    expect(detail.local, isNot(detail.accent));
    expect(_verify(detail, 'custom plus artwork'), 256);
  });
}

Iterable<(VisualPreferences, Brightness)> _recipes() sync* {
  for (final family in PaletteFamily.values) {
    for (final mode in Brightness.values) {
      final catDark =
          family == PaletteFamily.catppuccin && mode == Brightness.dark;
      for (final flavor
          in catDark ? CatFlavor.values : const [CatFlavor.mocha]) {
        for (final surface in SurfaceTreatment.values) {
          if (mode == Brightness.light &&
              surface == SurfaceTreatment.deepBlack) {
            continue;
          }
          yield (
            VisualPreferences(
              palette: family,
              flavor: flavor,
              surface: surface,
            ),
            mode,
          );
        }
      }
    }
  }
}

int _verify(VisualRoles r, String label) {
  var count = 0;
  void check(List<Color> foregrounds, List<Color> backings, double floor) {
    for (final fg in foregrounds) {
      for (final bg in backings) {
        final a = Color(fg.toARGB32()).computeLuminance() + .05;
        final b = Color(bg.toARGB32()).computeLuminance() + .05;
        final ratio = a > b ? a / b : b / a;
        if (fg.a != 1 || bg.a != 1 || ratio < floor) {
          fail('$label $fg on $bg produced $ratio, required $floor');
        }
        count++;
      }
    }
  }

  final surfaces = [
    r.bg,
    r.card,
    r.pan,
    r.subdued,
    r.selected,
    r.subtle,
    r.header,
  ];
  check(
    [r.text, r.muted, r.link, r.action, r.success, r.warning, r.error, r.info],
    surfaces,
    4.5,
  );
  check([r.input, r.disabled, r.ring, r.edge, r.localEdge], surfaces, 3);
  check([r.icon, r.localIcon, r.accent, r.local], surfaces, 3);
  check([r.progress, r.localProgress], [...surfaces, r.track], 3);
  final focused = [
    for (final base in [r.bg, r.card, r.pan, r.selected, r.subtle])
      Color.alphaBlend(r.focusOverlay, base),
  ];
  check(
    [r.text, r.muted, r.link, r.action, r.success, r.warning, r.error, r.info],
    focused,
    4.5,
  );
  check(
    [
      r.input,
      r.disabled,
      r.edge,
      r.localEdge,
      r.icon,
      r.localIcon,
      r.accent,
      r.local,
      r.progress,
      r.localProgress,
    ],
    focused,
    3,
  );
  check([r.onAccent], [r.accent, r.hover, r.pressed], 4.5);
  check([r.onLocal], [r.local, r.localHover], 4.5);
  check([r.sideText, r.sideMuted], [r.side], 4.5);
  check([r.sideInk], [r.side, r.sidePick], 4.5);
  check([r.sideFocus], [r.side, r.sidePick], 3);
  check([r.c0, r.c1, r.c2, r.c3, r.c4], [r.bg, r.card, r.pan, r.track], 3);
  return count;
}
