/// Theme builders, fixed palette values, radii, and shared animation timings.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'tsundoku_tokens.dart';
import 'visual_preferences.dart';
import 'visual_roles.dart';

/// Fixed palette values. Theme-dependent colors come from [TsundokuTheme].
abstract final class TsundokuPalette {
  // Invariant geometry and remaining content-specific colors.
  static const double radiusSelector = 6.0;
  static const double radiusField = Workspace.radius;
  static const double radiusBox = Workspace.panelRadius;
  static const Color successLine = Color(0xFF34D399);
  static const double scrollbarWidth = 4;
  static const double scrollbarContentInset = 24;

  /// `--ease-tap: cubic-bezier(0.2, 0, 0, 1)`.
  static const Cubic easeTap = Cubic(0.2, 0, 0, 1);

  /// Entry curve for popovers, dialogs, and navigation transitions.
  static const Cubic curveEnter = Cubic(0.16, 1, 0.3, 1);

  /// `.view-fade` — 150ms; dialog — 150ms; popover — 140ms.
  static const Duration durationViewFade = Workspace.settle;
  static const Duration durationModal = Workspace.settle;
  static const Duration durationPopover = Workspace.quick;
}

/// Resolve once per appearance change. No Material seed or generated tones.
ThemeData buildTsundokuTheme({TsundokuTheme? tokens}) {
  final theme = tokens ?? TsundokuTheme.obsidian;
  final r = theme.roles;
  final touch = switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => true,
    _ => false,
  };
  final density = theme.preferences.density;
  final height = touch ? Workspace.touch : theme.controlHeight;
  final compact = !touch && density == InterfaceDensity.compact;
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(TsundokuPalette.radiusField),
  );
  final panel = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(TsundokuPalette.radiusBox),
    side: BorderSide(color: r.line),
  );
  final menu = MenuStyle(
    backgroundColor: WidgetStatePropertyAll(r.pan),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(panel),
  );
  final inputs = _inputs(r, compact);
  final buttons = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(height, height)),
    shape: WidgetStatePropertyAll(shape),
    elevation: const WidgetStatePropertyAll(0),
    animationDuration: theme.reducedMotion
        ? Duration.zero
        : TsundokuPalette.durationPopover,
    splashFactory: NoSplash.splashFactory,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? r.disabled
          : states.contains(WidgetState.selected)
          ? r.link
          : r.text,
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return Colors.transparent;
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.selected)) {
        return r.selected;
      }
      return states.contains(WidgetState.hovered)
          ? r.subtle
          : Colors.transparent;
    }),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(width: 2, color: r.ring)
          : BorderSide.none,
    ),
  );
  final filled = buttons.copyWith(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.disabled) ? r.disabled : r.onAccent,
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return r.subdued;
      if (states.contains(WidgetState.pressed)) return r.pressed;
      return states.contains(WidgetState.hovered) ? r.hover : r.accent;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return BorderSide.none;
      // The focused stroke is inset against the fill. The ring role alone
      // can match that fill exactly on a high-contrast palette.
      if (states.contains(WidgetState.focused)) {
        return BorderSide(width: 2, color: r.onAccent);
      }
      return BorderSide.none;
    }),
  );
  final outlined = buttons.copyWith(
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(width: 2, color: r.ring);
      }
      return BorderSide(color: r.line);
    }),
  );

  final stateLayer = WidgetStateProperty.resolveWith<Color>((states) {
    if (states.contains(WidgetState.disabled)) return Colors.transparent;
    if (states.contains(WidgetState.focused)) {
      return r.focusOverlay;
    }
    if (states.contains(WidgetState.pressed)) return r.selected;
    return Colors.transparent;
  });
  final toggle = WidgetStateProperty.resolveWith<Color>((states) {
    if (states.contains(WidgetState.disabled)) return r.disabled;
    if (states.contains(WidgetState.error)) return r.error;
    return states.contains(WidgetState.selected) ? r.edge : r.input;
  });
  final dateInk = WidgetStateProperty.resolveWith<Color>((states) {
    if (states.contains(WidgetState.disabled)) return r.disabled;
    return states.contains(WidgetState.selected) ? r.onAccent : r.text;
  });
  final dateFill = WidgetStateProperty.resolveWith<Color>((states) {
    if (states.contains(WidgetState.disabled)) return r.subdued;
    if (states.contains(WidgetState.selected)) return r.accent;
    if (states.contains(WidgetState.focused) ||
        states.contains(WidgetState.pressed)) {
      return r.selected;
    }
    return states.contains(WidgetState.hovered) ? r.subtle : Colors.transparent;
  });
  const clear = WidgetStatePropertyAll(Colors.transparent);

  return ThemeData(
    useMaterial3: true,
    brightness: theme.brightness,
    extensions: <ThemeExtension<dynamic>>[theme],
    fontFamily: 'Inter',
    fontFamilyFallback: const [
      'Segoe UI',
      'Roboto',
      'Yu Gothic',
      'Segoe UI Emoji',
    ],
    textTheme: _type(r.text, density),
    primaryTextTheme: _type(r.onAccent, density),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: touch
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap,
    colorScheme: _scheme(r, theme.brightness),
    primaryColor: r.accent,
    primaryColorLight: r.selected,
    primaryColorDark: r.pressed,
    scaffoldBackgroundColor: r.bg,
    canvasColor: r.bg,
    cardColor: r.card,
    secondaryHeaderColor: r.subdued,
    hoverColor: r.subtle,
    focusColor: r.focusOverlay,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    dividerColor: r.line,
    disabledColor: r.disabled,
    unselectedWidgetColor: r.input,
    hintColor: r.muted,
    applyElevationOverlayColor: false,
    iconTheme: IconThemeData(color: r.text),
    primaryIconTheme: IconThemeData(color: r.onAccent),
    filledButtonTheme: FilledButtonThemeData(style: filled),
    elevatedButtonTheme: ElevatedButtonThemeData(style: filled),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined),
    textButtonTheme: TextButtonThemeData(style: buttons),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: outlined.copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: Workspace.related),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? r.disabled
              : states.contains(WidgetState.selected)
              ? theme.textPrimary
              : theme.textMuted,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ||
                  states.contains(WidgetState.pressed)
              ? r.selected
              : states.contains(WidgetState.hovered)
              ? r.subtle
              : theme.bgSurface,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: buttons.copyWith(
        iconSize: const WidgetStatePropertyAll(Workspace.icon),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? r.disabled
              : states.contains(WidgetState.selected)
              ? r.link
              : r.icon,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: shape,
      backgroundColor: r.pan,
      disabledColor: r.subdued,
      selectedColor: r.selected,
      secondarySelectedColor: r.selected,
      checkmarkColor: r.text,
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return BorderSide.none;
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: r.ring, width: Workspace.focusWidth);
        }
        return BorderSide.none;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      overlayColor: stateLayer,
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.subdued;
        if (!states.contains(WidgetState.selected)) return Colors.transparent;
        return states.contains(WidgetState.error) ? r.error : r.accent;
      }),
      checkColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.disabled;
        return states.contains(WidgetState.error) ? _ink(r.error) : r.onAccent;
      }),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: r.ring, width: 2);
        }
        if (states.contains(WidgetState.selected)) return BorderSide.none;
        return BorderSide(color: toggle.resolve(states), width: 1.5);
      }),
    ),
    radioTheme: RadioThemeData(fillColor: toggle, overlayColor: stateLayer),
    switchTheme: SwitchThemeData(
      overlayColor: stateLayer,
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) ? r.ring : Colors.transparent,
      ),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.disabled;
        return states.contains(WidgetState.selected) ? r.onAccent : r.input;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.subdued;
        return states.contains(WidgetState.selected) ? r.accent : r.subdued;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: r.progress,
      inactiveTrackColor: r.track,
      thumbColor: r.progress,
      overlayColor: r.ring.withValues(alpha: .22),
      disabledActiveTrackColor: r.disabled,
      disabledInactiveTrackColor: r.subdued,
      disabledThumbColor: r.disabled,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: r.pan,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: r.pan,
      headerForegroundColor: r.text,
      todayBorder: BorderSide(color: r.edge),
      todayForegroundColor: dateInk,
      todayBackgroundColor: dateFill,
      dayForegroundColor: dateInk,
      dayBackgroundColor: dateFill,
      dayOverlayColor: clear,
      yearForegroundColor: dateInk,
      yearBackgroundColor: dateFill,
      yearOverlayColor: clear,
      rangeSelectionBackgroundColor: r.selected,
      rangeSelectionOverlayColor: clear,
    ),
    cardTheme: CardThemeData(color: r.card, elevation: 0, shape: panel),
    dialogTheme: DialogThemeData(
      backgroundColor: r.pan,
      surfaceTintColor: Colors.transparent,
      barrierColor: Colors.black54,
      shape: panel,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: r.pan,
      modalBackgroundColor: r.pan,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: r.pan,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: panel,
    ),
    menuTheme: MenuThemeData(style: menu),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: menu,
      inputDecorationTheme: inputs,
      textStyle: TextStyle(color: r.text),
    ),
    inputDecorationTheme: inputs,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: r.edge,
      selectionColor: r.selected,
      selectionHandleColor: r.edge,
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: r.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: r.text,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(TsundokuPalette.scrollbarWidth),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? r.edge
            : r.input,
      ),
      trackVisibility: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.dragged),
      ),
      trackColor: WidgetStatePropertyAll(r.card),
      trackBorderColor: WidgetStatePropertyAll(r.card),
      radius: const Radius.circular(999),
      crossAxisMargin: 0,
      mainAxisMargin: 0,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: r.progress,
      linearTrackColor: r.track,
      circularTrackColor: r.track,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: r.pan,
        borderRadius: BorderRadius.circular(TsundokuPalette.radiusSelector),
        border: Border.all(color: r.line),
      ),
      textStyle: TextStyle(fontFamily: 'Inter', fontSize: 12, color: r.text),
    ),
  );
}

// Keep the same label, padding and alignment geometry as the focus/error
// outlines. A regular underline changes the editable baseline on focus.
class _FieldBaseline extends UnderlineInputBorder {
  const _FieldBaseline({
    required super.borderSide,
    required super.borderRadius,
  });

  @override
  bool get isOutline => true;
}

InputDecorationThemeData _inputs(VisualRoles r, bool compact) {
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(TsundokuPalette.radiusField),
        borderSide: BorderSide(color: color, width: width),
      );
  final resting = _FieldBaseline(
    borderRadius: BorderRadius.circular(TsundokuPalette.radiusField),
    borderSide: BorderSide(color: r.input),
  );
  return InputDecorationThemeData(
    filled: true,
    fillColor: r.card,
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,
    isDense: compact,
    border: resting,
    enabledBorder: resting,
    disabledBorder: outline(r.line),
    focusedBorder: outline(r.ring, 2),
    errorBorder: outline(r.error),
    focusedErrorBorder: outline(r.error, 2),
    hintStyle: TextStyle(color: r.muted),
    labelStyle: TextStyle(color: r.muted),
    floatingLabelStyle: TextStyle(color: r.link),
    errorStyle: TextStyle(color: r.error),
  );
}

Color _ink(Color fill) =>
    fill.computeLuminance() > .179 ? Colors.black : Colors.white;

ColorScheme _scheme(VisualRoles r, Brightness brightness) => ColorScheme(
  brightness: brightness,
  primary: r.accent,
  onPrimary: r.onAccent,
  primaryContainer: r.selected,
  onPrimaryContainer: r.link,
  primaryFixed: r.selected,
  primaryFixedDim: r.subtle,
  onPrimaryFixed: r.text,
  onPrimaryFixedVariant: r.link,
  secondary: r.link,
  onSecondary: _ink(r.link),
  secondaryContainer: r.subdued,
  onSecondaryContainer: r.text,
  secondaryFixed: r.subdued,
  secondaryFixedDim: r.subtle,
  onSecondaryFixed: r.text,
  onSecondaryFixedVariant: r.muted,
  tertiary: r.info,
  onTertiary: _ink(r.info),
  tertiaryContainer: r.subtle,
  onTertiaryContainer: r.text,
  tertiaryFixed: r.subtle,
  tertiaryFixedDim: r.selected,
  onTertiaryFixed: r.text,
  onTertiaryFixedVariant: r.info,
  error: r.error,
  onError: _ink(r.error),
  errorContainer: r.subdued,
  onErrorContainer: r.error,
  surface: r.bg,
  onSurface: r.text,
  surfaceDim: r.bg,
  surfaceBright: r.pan,
  surfaceContainerLowest: r.bg,
  surfaceContainerLow: r.card,
  surfaceContainer: r.subdued,
  surfaceContainerHigh: r.pan,
  surfaceContainerHighest: r.pan,
  onSurfaceVariant: r.muted,
  outline: r.input,
  outlineVariant: r.line,
  shadow: Colors.black,
  scrim: Colors.black,
  inverseSurface: r.text,
  onInverseSurface: r.bg,
  inversePrimary: r.bg,
  surfaceTint: Colors.transparent,
);

TextTheme _type(Color color, InterfaceDensity density) {
  final extra = switch (density) {
    InterfaceDensity.compact => 0.0,
    InterfaceDensity.standard => 1.0,
    InterfaceDensity.comfortable => 2.0,
  };
  TextStyle style(double size, FontWeight weight) => TextStyle(
    color: color,
    fontSize: size,
    fontWeight: weight,
    height: size >= 20 ? 1.25 : 1.4,
    letterSpacing: 0,
  );
  return TextTheme(
    displayLarge: style(48, FontWeight.w700),
    displayMedium: style(40, FontWeight.w700),
    displaySmall: style(34, FontWeight.w700),
    headlineLarge: style(30, FontWeight.w700),
    headlineMedium: style(26, FontWeight.w700),
    headlineSmall: style(22, FontWeight.w600),
    titleLarge: style(20, FontWeight.w600),
    titleMedium: style(16 + extra, FontWeight.w600),
    titleSmall: style(14 + extra, FontWeight.w600),
    bodyLarge: style(16 + extra, FontWeight.w400),
    bodyMedium: style(14 + extra, FontWeight.w400),
    bodySmall: style(12 + extra, FontWeight.w400),
    labelLarge: style(14 + extra, FontWeight.w600),
    labelMedium: style(13 + extra, FontWeight.w500),
    labelSmall: style(12 + extra, FontWeight.w500),
  );
}
