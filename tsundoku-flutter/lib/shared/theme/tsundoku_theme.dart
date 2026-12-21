/// Theme builders, fixed palette values, radii, and shared animation timings.
library;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'tsundoku_tokens.dart';
import 'visual_preferences.dart';
import 'visual_roles.dart';

/// Fixed palette values. Theme-dependent colors come from [TsundokuTheme].
abstract final class TsundokuPalette {
  // daisyUI theme `tsundoku`.
  static const Color base300 = Color(0xFF14171F);
  static const Color primaryContent = Color(0xFFFFFFFF);
  static const Color secondaryContent = Color(0xFF101114);
  static const Color neutral = Color(0xFF242D42);
  static const Color info = Color(0xFF7DD3FC);
  static const Color daisySuccess = Color(0xFF2EA879);
  static const Color daisyWarning = Color(0xFFC2821B);
  static const Color daisyError = Color(0xFFE05265);

  // Selector, field, and panel corner radii.
  static const double radiusSelector = 6.0;
  static const double radiusField = 8.0;
  static const double radiusBox = 12.0;

  // Fixed application palette colors.
  static const Color subtleSurface = Color.fromRGBO(255, 255, 255, 0.06);
  static const Color cardHover = Color(0xFF1A1E28);
  static const Color panel = Color(0xFF1A1E28);
  static const Color panelRaised = Color(0xFF1A1E28);
  static const Color overlayStrong = Color(0xFF1E222D);
  static const Color accentLine = Color(0xFF7786EE);
  static const Color accentDeep = Color(0xFF6B58EB);
  static const Color inkFaint = Color(0xFF93C5FD);
  static const Color infoSoft = Color(0xFF7DD3FC);
  static const Color infoLine = Color(0xFF66C0F4);
  static const Color successSoft = Color(0xFF86EFAC);
  static const Color successLine = Color(0xFF34D399);
  static const Color successDeep = Color(0xFF13231B);
  static const Color successSurface = Color(0xFF0F241D);
  static const Color warningLine = Color(0xFFD97706);
  static const Color warningSurface = Color(0xFF281E0E);
  static const Color dangerSurface = Color(0xFF2B1016);
  static const Color scoreBg = Color(0xFF4A63C9);
  static const Color posterSurface = Color(0xFF131520);
  static const Color track = Color(0xFF2A3040);
  static const Color trackDeep = Color(0xFF12151C);
  static const Color trackMid = Color(0xFF14171F);
  static const Color trackSoft = Color(0xFF1A1E28);
  static const Color trackFaint = Color(0xFF161A22);
  static const Color trackAlt = Color(0xFF181B24);
  static const Color brandBlue = Color(0xFF2563EB);
  static const Color brandGreen = Color(0xFF228B57);
  static const Color brandSky = Color(0xFF38BDF8);
  static const Color slateDeep = Color(0xFF032541);

  // Muted solid-button colors maintain contrast against dark surfaces.
  static const Color indigo600 = Color(0xFF4338CA);
  static const Color indigo500 = Color(0xFF4F46E5);
  static const Color rose600 = Color(0xFF9F2437);
  static const Color rose500 = Color(0xFFB92B42);
  static const Color emerald600 = Color(0xFF1B7348);
  static const Color emerald500 = Color(0xFF228B57);
  static const Color amber500 = Color(0xFFB87C14);
  static const Color amber600 = Color(0xFF9A650D);

  // Shared scrollbar styling.
  static const Color scrollbarThumb = Color(0xFF2B3348);
  static const Color scrollbarThumbHover = Color(0xFF39435C);
  static const Color thinScrollbarThumb = Color(0xFF39435C);
  static const Color thinScrollbarThumbHover = Color(0xFF4A5573);
  static const double scrollbarWidth = 4;
  static const double scrollbarContentInset = 24;

  /// `--ease-tap: cubic-bezier(0.2, 0, 0, 1)`.
  static const Cubic easeTap = Cubic(0.2, 0, 0, 1);

  /// Entry curve for popovers, dialogs, and navigation transitions.
  static const Cubic curveEnter = Cubic(0.16, 1, 0.3, 1);

  /// `.view-fade` — 150ms; dialog — 150ms; popover — 140ms.
  static const Duration durationViewFade = Duration(milliseconds: 150);
  static const Duration durationModal = Duration(milliseconds: 150);
  static const Duration durationPopover = Duration(milliseconds: 140);
}

/// Resolve once per appearance change. No Material seed or generated tones.
ThemeData buildTsundokuTheme({TsundokuTheme? tokens}) {
  final theme = tokens ?? TsundokuTheme.obsidian;
  final r = theme.roles;
  final touch = switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
    _ => false,
  };
  final density = theme.preferences.density;
  final height = touch ? 48.0 : theme.controlHeight;
  final compact = !touch && density == InterfaceDensity.compact;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(TsundokuPalette.radiusField));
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
    animationDuration: theme.reducedMotion ? Duration.zero : TsundokuPalette.durationPopover,
    splashFactory: NoSplash.splashFactory,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? r.disabled : r.link,
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return r.subdued;
      if (states.contains(WidgetState.pressed) || states.contains(WidgetState.selected)) {
        return r.selected;
      }
      return states.contains(WidgetState.hovered) ? r.subtle : Colors.transparent;
    }),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(width: 2, color: r.ring)
          : BorderSide.none,
    ),
  );
  final filled = buttons.copyWith(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? r.disabled : r.onAccent,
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
      return BorderSide(color: r.edge);
    }),
  );
  final outlined = buttons.copyWith(
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) return BorderSide(width: 2, color: r.ring);
      return BorderSide(color: states.contains(WidgetState.disabled) ? r.line : r.input);
    }),
  );

  final stateLayer = WidgetStateProperty.resolveWith<Color>((states) {
    if (states.contains(WidgetState.disabled)) return Colors.transparent;
    if (states.contains(WidgetState.focused)) return r.ring.withValues(alpha: .22);
    if (states.contains(WidgetState.pressed)) return r.selected;
    return states.contains(WidgetState.hovered) ? r.subtle : Colors.transparent;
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
    if (states.contains(WidgetState.focused) || states.contains(WidgetState.pressed)) {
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
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Yu Gothic', 'Segoe UI Emoji'],
    textTheme: _type(r.text, density),
    primaryTextTheme: _type(r.onAccent, density),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: touch ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
    colorScheme: _scheme(r, theme.brightness),
    primaryColor: r.accent,
    primaryColorLight: r.selected,
    primaryColorDark: r.pressed,
    scaffoldBackgroundColor: r.bg,
    canvasColor: r.bg,
    cardColor: r.card,
    secondaryHeaderColor: r.subdued,
    hoverColor: r.subtle,
    focusColor: r.ring.withValues(alpha: .22),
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
    iconButtonTheme: IconButtonThemeData(style: buttons),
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
        if (states.contains(WidgetState.focused)) return BorderSide(color: r.ring, width: 2);
        if (states.contains(WidgetState.hovered)) return BorderSide(color: r.edge, width: 2);
        return BorderSide(color: toggle.resolve(states), width: 2);
      }),
    ),
    radioTheme: RadioThemeData(fillColor: toggle, overlayColor: stateLayer),
    switchTheme: SwitchThemeData(
      overlayColor: stateLayer,
      trackOutlineColor: toggle,
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.disabled;
        return states.contains(WidgetState.selected) ? r.onAccent : r.input;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return r.subdued;
        return states.contains(WidgetState.selected) ? r.accent : r.track;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: r.progress,
      inactiveTrackColor: r.track,
      thumbColor: r.edge,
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
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.hovered) || states.contains(WidgetState.dragged)
              ? r.edge
              : r.input),
      trackVisibility: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) || states.contains(WidgetState.dragged),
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

InputDecorationThemeData _inputs(VisualRoles r, bool compact) {
  OutlineInputBorder outline(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(TsundokuPalette.radiusField),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecorationThemeData(
    filled: true,
    fillColor: r.card,
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,
    isDense: compact,
    border: outline(r.input),
    enabledBorder: outline(r.input),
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

Color _ink(Color fill) => fill.computeLuminance() > .179 ? Colors.black : Colors.white;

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
