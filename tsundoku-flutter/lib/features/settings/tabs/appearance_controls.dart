import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/server_session.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/appearance.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/theme/visual_preferences.dart';
import '../../../shared/theme/visual_roles.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';

/// Only the Apply button calls the device settings owner. Picker edits publish
/// a temporary override, independently of server settings and the app locale.
class AppearanceControls extends ConsumerStatefulWidget {
  const AppearanceControls({super.key, this.embedded = true});
  final bool embedded;

  @override
  ConsumerState<AppearanceControls> createState() => _AppearanceControlsState();
}

enum _SaveState { idle, saving, failed, saved }

class _AppearanceControlsState extends ConsumerState<AppearanceControls> {
  late final _preview = ref.read(visualPreviewProvider.notifier);
  final _hexFocus = FocusNode();
  late final TextEditingController _hex;
  VisualPreferences? _draft;
  bool _reset = false;
  bool _invalid = false;
  bool _picker = false;
  _SaveState _status = _SaveState.idle;

  VisualPreferences get _confirmed =>
      ref.read(uiSettingsProvider).visualPreferences;

  @override
  void initState() {
    super.initState();
    // Initialize while the provider scope is still mounted.
    _hex = TextEditingController(text: _confirmed.customHex);
  }

  @override
  void dispose() {
    final active = _draft;
    if (active != null) {
      final owner = _preview;
      scheduleMicrotask(() => owner.release(active));
    }
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _edit(VisualPreferences next, {bool syncText = false}) {
    if (_status == _SaveState.saving) return;
    if (syncText) _hex.text = next.customHex;
    setState(() {
      _invalid = VisualPreferences.parseHex(_hex.text) == null;
      _status = _SaveState.idle;
      // Use a distinct instance even on reset, for ownership-safe cleanup.
      _draft = next.copyWith();
    });
    _publishDraft();
  }

  void _publishDraft() {
    final value = _draft;
    final changed = _invalid || _reset || value != _confirmed;
    _preview.preview(
      value,
      onDiscard: changed
          ? () {
              if (mounted && identical(value, _draft)) _finish(_SaveState.idle);
            }
          : null,
    );
  }

  void _finish(_SaveState status) {
    final active = _draft;
    if (active != null) _preview.release(active);
    _hex.text = _confirmed.customHex;
    setState(() {
      _invalid = false;
      _reset = false;
      _draft = null;
      _status = status;
    });
  }

  Future<void> _apply() async {
    if (_invalid) {
      _hexFocus.requestFocus();
      final target = _hexFocus.context;
      if (target != null) await Scrollable.ensureVisible(target, alignment: .5);
      return;
    }
    final value = _draft;
    if (value == null || _status == _SaveState.saving) return;
    final guarded = ref.read(uiSettingsProvider).visualReplacementRequired;
    if (guarded) {
      final t = ref.read(tProvider);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            scrollable: true,
            title: Text(t.appearance.replaceTitle),
            content: Text(t.appearance.replaceWarning),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t.common.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(t.appearance.replace),
              ),
            ],
          );
        },
      );
      if (!mounted || confirmed != true || !identical(_draft, value)) return;
    }

    final host = Navigator.of(context, rootNavigator: true);
    final epoch = ref.read(serverSessionEpochProvider);
    setState(() => _status = _SaveState.saving);
    // Apply has been confirmed. Retain the preview without a discard action.
    _preview.preview(value);
    try {
      await ref
          .read(uiSettingsProvider.notifier)
          .saveVisualPreferences(
            value,
            replaceUnsupported: guarded,
            reset: _reset,
          );
    } catch (_) {
      if (mounted &&
          identical(_draft, value) &&
          TickerMode.valuesOf(context).enabled) {
        setState(() => _status = _SaveState.failed);
        _publishDraft();
        return;
      }
      // The pane can be hidden or disposed while its write is in the queue.
      // Report in the original session only, without retaining a retry action.
      if (mounted) _finish(_SaveState.idle);
      if (!host.mounted) return;
      final scope = ProviderScope.containerOf(host.context, listen: false);
      if (scope.read(serverSessionEpochProvider) != epoch) return;
      final t = scope.read(tProvider);
      scope
          .read(toastStoreProvider.notifier)
          .show(
            ToastOptions(
              title: t.toast.actionFailed,
              description: t.appearance.failed,
              type: ToastType.error,
            ),
          );
      return;
    }
    if (mounted) _finish(_SaveState.saved);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final a = t.appearance;
    final th = TsundokuTheme.of(context);
    final text = Theme.of(context).textTheme;
    final VisualPreferences prefs =
        _draft ??
        ref.watch<VisualPreferences>(
          uiSettingsProvider.select((s) => s.visualPreferences),
        );
    final guarded = ref.watch(
      uiSettingsProvider.select((s) => s.visualReplacementRequired),
    );
    final system = ref.watch(systemAccentProvider);
    final saving = _status == _SaveState.saving;
    final light = th.brightness == Brightness.light;
    final black = prefs.surface == SurfaceTreatment.deepBlack;
    final unavailable =
        prefs.accentSource == AccentSource.system && system == null;
    final gap = th.gap;

    ref.listen(
      uiSettingsProvider.select((s) => s.visualPreferences.customHex),
      (_, next) {
        if (_draft == null) _hex.text = next;
      },
    );

    // Settings panes are kept alive by IndexedStack. End an unconfirmed
    // preview when leaving this pane, even when it is not disposed.
    if (!TickerMode.valuesOf(context).enabled && _draft != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !TickerMode.valuesOf(context).enabled &&
            _draft != null) {
          _finish(_status == _SaveState.saving ? _status : _SaveState.idle);
        }
      });
    }

    void pick(Color color) => _edit(
      prefs.copyWith(accentSource: AccentSource.custom, customAccent: color),
      syncText: true,
    );

    final status = switch (_status) {
      _SaveState.saving => t.common.saving,
      _SaveState.failed => a.failed,
      _SaveState.saved => a.saved,
      _SaveState.idle => _draft != null ? a.preview : a.device,
    };
    return AbsorbPointer(
      absorbing: saving,
      child: ExcludeFocus(
        excluding: saving,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: th.padding,
          children: [
            _Setting(
              title: widget.embedded
                  ? t.settingsModal.appearance.title
                  : t.settingsModal.appearance.description,
              description: status,
              header: true,
              control: OutlinedButton(
                key: const ValueKey('appearance-reset'),
                onPressed: () {
                  _reset = true;
                  _edit(const VisualPreferences(), syncText: true);
                },
                child: Text(a.resetVisual),
              ),
            ),
            if (guarded) Text(a.replaceWarning, style: text.bodyMedium),
            SettingsCard(
              child: Column(
                spacing: gap,
                children: [
                  _Setting(
                    title: a.brightness,
                    description: prefs.brightness == ThemeMode.system
                        ? a.effective(value: light ? a.light : a.dark)
                        : null,
                    control: _choices(prefs.brightness, {
                      ThemeMode.dark: a.dark,
                      ThemeMode.light: a.light,
                      ThemeMode.system: a.system,
                    }, (v) => _edit(prefs.copyWith(brightness: v))),
                  ),
                  const Divider(),
                  _Setting(
                    title: a.surface,
                    description: light && black ? a.rememberBlack : a.darkOnly,
                    control: _choices(
                      light && black ? SurfaceTreatment.neutral : prefs.surface,
                      {
                        SurfaceTreatment.neutral: a.neutral,
                        SurfaceTreatment.tinted: a.tinted,
                        SurfaceTreatment.deepBlack: a.black,
                      },
                      (v) => _edit(prefs.copyWith(surface: v)),
                    ),
                  ),
                ],
              ),
            ),
            _Setting(
              title: a.palette,
              header: true,
              description: a.paired,
              control: prefs.palette != PaletteFamily.catppuccin
                  ? null
                  : _Setting(
                      title: a.darkFlavor,
                      description: a.latte,
                      control: _choices(prefs.flavor, {
                        CatFlavor.frappe: a.frappe,
                        CatFlavor.macchiato: a.macchiato,
                        CatFlavor.mocha: a.mocha,
                      }, (v) => _edit(prefs.copyWith(flavor: v))),
                    ),
            ),
            _PaletteGrid(
              preferences: prefs,
              labels: t,
              onSelect: (family) => _edit(prefs.copyWith(palette: family)),
            ),
            SettingsCard(
              child: Column(
                spacing: gap,
                children: [
                  _Setting(
                    title: t.settingsModal.appearance.accentColorTitle,
                    description: unavailable ? a.unavailable : a.paletteDefault,
                    control: _choices(
                      prefs.accentSource,
                      {
                        AccentSource.palette: a.palette,
                        AccentSource.custom: a.custom,
                        if (system != null || unavailable)
                          AccentSource.system: a.system,
                      },
                      (v) => _edit(
                        prefs.copyWith(accentSource: v),
                        syncText: true,
                      ),
                    ),
                  ),
                  const Divider(),
                  _Setting(
                    title: a.color,
                    description: a.colorHint,
                    control: Wrap(
                      spacing: Workspace.tight,
                      runSpacing: Workspace.related,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final seed in _swatches)
                          _Swatch(
                            color: seed,
                            label: a.swatch(value: _code(seed)),
                            onTap: () => pick(seed),
                            selected:
                                prefs.accentSource == AccentSource.custom &&
                                seed == prefs.customAccent,
                          ),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(120),
                          child: Semantics(
                            label: a.hex,
                            child: TsundokuTextField(
                              key: const ValueKey('appearance-hex'),
                              focusNode: _hexFocus,
                              controller: _hex,
                              borderColor: _invalid ? th.roles.error : null,
                              onChanged: (input) {
                                final parsed = VisualPreferences.parseHex(
                                  input,
                                );
                                _edit(
                                  parsed == null
                                      ? prefs
                                      : prefs.copyWith(
                                          accentSource: AccentSource.custom,
                                          customAccent: parsed,
                                        ),
                                );
                              },
                            ),
                          ),
                        ),
                        TextButton.icon(
                          icon: Icon(
                            _picker ? Icons.expand_less : Icons.expand_more,
                          ),
                          label: Text(a.picker),
                          onPressed: () => setState(() => _picker = !_picker),
                        ),
                      ],
                    ),
                  ),
                  if (_invalid)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        a.invalid,
                        style: text.bodyMedium?.copyWith(color: th.roles.error),
                      ),
                    ),
                  if (_picker) ...[
                    _Mixer(color: prefs.customAccent, onPick: pick, labels: t),
                    Text(a.legacyHint, style: text.bodySmall),
                  ],
                  _Setting(
                    title: a.effectiveColor(value: _code(th.roles.accent)),
                    control: Container(
                      height: Workspace.iconLarge,
                      width: Workspace.spacious,
                      decoration: BoxDecoration(
                        color: th.roles.accent,
                        border: Border.all(color: th.roles.edge),
                        borderRadius: BorderRadius.circular(Workspace.radius),
                      ),
                    ),
                  ),
                  const Divider(),
                  _Setting(
                    title: a.artwork,
                    description: a.artworkHint,
                    control: Wrap(
                      spacing: gap,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _DetailSample(prefs: prefs, label: a.artworkSample),
                        Semantics(
                          label: a.artwork,
                          child: Switch(
                            key: const ValueKey('appearance-artwork'),
                            value: prefs.artwork,
                            onChanged: (v) => _edit(prefs.copyWith(artwork: v)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  _Setting(
                    title: a.density,
                    control: _choices(prefs.density, {
                      InterfaceDensity.compact: a.compact,
                      InterfaceDensity.standard: a.standard,
                      InterfaceDensity.comfortable: a.comfortable,
                    }, (v) => _edit(prefs.copyWith(density: v))),
                  ),
                  const Divider(),
                  _Setting(
                    title: a.motion,
                    description: a.motionHint,
                    control: _choices(prefs.motion, {
                      MotionPreference.system: a.system,
                      MotionPreference.reduced: a.reduced,
                    }, (v) => _edit(prefs.copyWith(motion: v))),
                  ),
                ],
              ),
            ),
            if (_draft != null || _status == _SaveState.saved)
              Semantics(
                liveRegion: true,
                child: Text(
                  status,
                  style: text.bodyMedium?.copyWith(
                    color: _status == _SaveState.failed
                        ? th.roles.error
                        : th.textSecondary,
                  ),
                ),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: gap,
              runSpacing: gap,
              children: [
                TextButton(
                  key: const ValueKey('appearance-cancel'),
                  onPressed: _draft == null || saving
                      ? null
                      : () => _finish(_SaveState.idle),
                  child: Text(t.common.cancel),
                ),
                FilledButton(
                  key: const ValueKey('appearance-apply'),
                  onPressed: _draft == null || saving ? null : _apply,
                  child: Text(a.apply),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _choices<T>(
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) => TsundokuSegmentedControl<T>(
    value: value,
    expand: true,
    equalWidth: true,
    adaptive: true,
    itemHeight: TsundokuTheme.of(context).target(context),
    animateSelection: false,
    showCheckmark: true,
    options: [
      for (final option in options.entries)
        SegmentedOption(value: option.key, label: option.value),
    ],
    onChanged: onChanged,
  );
}

class _Setting extends StatelessWidget {
  const _Setting({
    required this.title,
    this.description,
    this.control,
    this.header = false,
  });
  final String title;
  final String? description;
  final Widget? control;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final th = TsundokuTheme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final inline =
            bounds.maxWidth >= MediaQuery.textScalerOf(context).scale(620);
        final gap = th.gap;
        final width = inline && control != null
            ? (bounds.maxWidth - gap) * .36
            : bounds.maxWidth;
        // Keep child identities stable while text or window size changes reflow the row.
        return Flex(
          direction: inline ? Axis.horizontal : Axis.vertical,
          spacing: gap,
          crossAxisAlignment: inline
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Workspace.tight,
                children: [
                  Semantics(
                    header: header,
                    child: Text(
                      title,
                      style: header ? text.titleMedium : text.titleSmall,
                    ),
                  ),
                  if (description != null)
                    Text(
                      description!,
                      style: text.bodySmall?.copyWith(color: th.textMuted),
                    ),
                ],
              ),
            ),
            if (control != null)
              SizedBox(
                width: inline ? bounds.maxWidth - width - gap : bounds.maxWidth,
                child: Align(
                  alignment: inline
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: control,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid({
    required this.preferences,
    required this.labels,
    required this.onSelect,
  });
  final VisualPreferences preferences;
  final Translations labels;
  final ValueChanged<PaletteFamily> onSelect;

  String _name(PaletteFamily family) {
    final a = labels.appearance;
    return switch (family) {
      PaletteFamily.graphite => a.graphite,
      PaletteFamily.lightGreen => a.lightGreen,
      PaletteFamily.logisticOne => a.logisticOne,
      PaletteFamily.openprofile => a.openprofile,
      PaletteFamily.qrafthive => a.qrafthive,
      PaletteFamily.raspberry => a.raspberry,
      PaletteFamily.tiesen => a.tiesen,
      PaletteFamily.catppuccin => a.catppuccin,
      PaletteFamily.fjord => a.fjord,
      PaletteFamily.sand => a.sand,
      PaletteFamily.evergreen => a.evergreen,
      PaletteFamily.monochrome => a.monochrome,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final minWidth = MediaQuery.textScalerOf(context).scale(148);
        final gap = theme.gap;
        final columns = ((bounds.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(1, 4);
        final width = (bounds.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final family in PaletteFamily.values)
              SizedBox(
                width: width,
                child: _PaletteCard(
                  key: ValueKey('appearance-${family.name}'),
                  title: _name(family),
                  selected: family == preferences.palette,
                  // Show the palette's own accent, not twelve copies of the custom override.
                  recipe: VisualRoles.resolve(
                    VisualPreferences(
                      palette: family,
                      flavor: preferences.flavor,
                      surface: preferences.surface,
                    ),
                    theme.brightness,
                  ),
                  onTap: () => onSelect(family),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PaletteCard extends StatefulWidget {
  const _PaletteCard({
    required super.key,
    required this.recipe,
    required this.selected,
    required this.title,
    required this.onTap,
  });
  final VisualRoles recipe;
  final bool selected;
  final String title;
  final VoidCallback onTap;

  @override
  State<_PaletteCard> createState() => _PaletteCardState();
}

class _PaletteCardState extends State<_PaletteCard> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final selected = widget.selected;
    final radius = BorderRadius.circular(Workspace.radius);
    return Semantics(
      button: true,
      selected: selected,
      label: widget.title,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Material(
        color: th.bgCard,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected ? th.roles.edge : th.borderSubtle,
            width: selected ? Workspace.focusWidth : Workspace.hairline,
          ),
          borderRadius: radius,
        ),
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (v) => setState(() => _focus = v),
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.all(Workspace.related),
            decoration: _focus
                ? BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: th.roles.ring,
                      width: Workspace.focusWidth,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  )
                : null,
            child: Column(
              spacing: Workspace.related,
              children: [
                ExcludeSemantics(
                  child: SizedBox(
                    height: Workspace.spacious,
                    width: double.infinity,
                    child: CustomPaint(painter: _MiniWorkspace(widget.recipe)),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check,
                        size: Workspace.iconSmall,
                        color: th.roles.link,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scale the decorative workspace as a single drawing, without building
/// additional themes, mock media lists or interactive controls.
class _MiniWorkspace extends CustomPainter {
  const _MiniWorkspace(this.roles);
  final VisualRoles roles;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x * size.width,
            y * size.height,
            w * size.width,
            h * size.height,
          ),
          const Radius.circular(Workspace.micro),
        ),
        paint..color = color,
      );
    }

    rect(0, 0, 1, 1, roles.bg);
    rect(0, 0, .26, 1, roles.side);
    rect(.03, .25, .19, .08, roles.sideText);
    rect(.01, .38, .24, .22, roles.sidePick);
    rect(.03, .45, .16, .08, roles.sideInk);
    rect(.03, .65, .19, .08, roles.sideMuted);
    rect(.3, .1, .66, .8, roles.card);
    rect(.33, .22, .38, .08, roles.text);
    rect(.33, .38, .52, .06, roles.muted);
    rect(.33, .53, .6, .26, roles.selected);
    rect(.36, .6, .24, .12, roles.accent);
  }

  @override
  bool shouldRepaint(_MiniWorkspace oldDelegate) => roles != oldDelegate.roles;
}

// Presets are explicit user colors, independent of all semantic theme roles.
final _swatches = [
  for (final value in [
    '#087F88',
    '#3579DA',
    '#E19633',
    '#BB3E61',
    '#69B44A',
    '#767676',
  ])
    VisualPreferences.parseHex(value)!,
];

String _code(Color value) => VisualPreferences(customAccent: value).customHex;

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.onTap,
    required this.selected,
  });
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return Semantics(
      selected: selected,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Container(
          width: Workspace.iconLarge,
          height: Workspace.iconLarge,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: th.roles.input),
          ),
          child: selected
              ? Icon(
                  Icons.check,
                  size: Workspace.iconSmall,
                  color: color.computeLuminance() > .179
                      ? Colors.black
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

class _Mixer extends StatelessWidget {
  const _Mixer({
    required this.color,
    required this.onPick,
    required this.labels,
  });
  final Color color;
  final ValueChanged<Color> onPick;
  final Translations labels;

  @override
  Widget build(BuildContext context) {
    final a = labels.appearance;
    final argb = color.toARGB32();
    return Column(
      children: [
        for (final channel in [(a.red, 16), (a.green, 8), (a.blue, 0)])
          _Setting(
            title: channel.$1,
            control: Semantics(
              label: channel.$1,
              child: Slider(
                divisions: 255,
                max: 255,
                value: ((argb >> channel.$2) & 255).toDouble(),
                semanticFormatterCallback: (v) => v.round().toString(),
                onChanged: (v) => onPick(
                  Color(
                    (argb & ~(255 << channel.$2)) | (v.round() << channel.$2),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DetailSample extends StatelessWidget {
  const _DetailSample({required this.prefs, required this.label});
  final VisualPreferences prefs;
  final String label;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final roles = prefs.artwork ? th.withArtwork(_swatches[2]).roles : th.roles;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: roles.header,
        borderRadius: BorderRadius.circular(Workspace.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Workspace.related),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Workspace.tight,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: roles.text),
            ),
            SizedBox(
              width: Workspace.spacious,
              height: Workspace.tight,
              child: ColoredBox(color: roles.localProgress),
            ),
          ],
        ),
      ),
    );
  }
}
