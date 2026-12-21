/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "reading").
///
/// Configure and validate reading speed, in minutes per page for books or minutes per chapter for manga.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart' show apiClientProvider, errorMessage;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';

class ReadingTab extends ConsumerStatefulWidget {
  const ReadingTab({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ReadingTab> createState() => _ReadingTabState();
}

class _ReadingTabState extends ConsumerState<ReadingTab> {
  late final TextEditingController _bookPageController;
  late final TextEditingController _mangaChapterController;
  late final Listenable _draft;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final uiSettings = ref.read(uiSettingsProvider);
    _bookPageController = TextEditingController(
      text: uiSettings.bookPageMinutes.toString(),
    );
    _mangaChapterController = TextEditingController(
      text: uiSettings.mangaChapterMinutes.toString(),
    );
    _draft = Listenable.merge([_bookPageController, _mangaChapterController]);
  }

  @override
  void dispose() {
    _bookPageController.dispose();
    _mangaChapterController.dispose();
    super.dispose();
  }

  void _toast({
    required String title,
    required String description,
    ToastType type = ToastType.info,
  }) {
    ref
        .read(toastStoreProvider.notifier)
        .show(ToastOptions(title: title, description: description, type: type));
  }

  Future<void> _handleSave(Translations t) async {
    if (_isSaving) return;

    final bookText = _bookPageController.text;
    final mangaText = _mangaChapterController.text;
    final bookMin = _parseMinutes(bookText);
    final mangaMin = _parseMinutes(mangaText);

    if (bookMin == null ||
        !bookMin.isFinite ||
        bookMin < 0.2 ||
        bookMin > 10.0) {
      _toast(
        title: t.settingsModal.reading.bookSpeedValidation,
        description: t.toast.descValidation,
        type: ToastType.error,
      );
      return;
    }

    if (mangaMin == null ||
        !mangaMin.isFinite ||
        mangaMin < 0.5 ||
        mangaMin > 30.0) {
      _toast(
        title: t.settingsModal.reading.mangaSpeedValidation,
        description: t.toast.descValidation,
        type: ToastType.error,
      );
      return;
    }

    final api = ref.read(apiClientProvider);
    setState(() => _isSaving = true);
    try {
      final saved = await ref
          .read(uiSettingsProvider.notifier)
          .setReadingSpeed(bookMin, mangaMin);
      if (!mounted || !identical(api, ref.read(apiClientProvider))) return;
      if (_bookPageController.text == bookText &&
          saved.bookPageMinutes != bookMin) {
        _bookPageController.text = saved.bookPageMinutes.toString();
      }
      if (_mangaChapterController.text == mangaText &&
          saved.mangaChapterMinutes != mangaMin) {
        _mangaChapterController.text = saved.mangaChapterMinutes.toString();
      }
      _toast(
        title: t.settingsModal.reading.savedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
      if (!mounted || !identical(api, ref.read(apiClientProvider))) return;
      _toast(
        title: t.toast.actionFailed,
        description: errorMessage(e, t.locale),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);
    final pace = uiSettingsProvider.select(
      (s) => (book: s.bookPageMinutes, manga: s.mangaChapterMinutes),
    );
    ref.listen(pace, (previous, next) {
      if (_isSaving || previous == null) return;
      if (previous.book != next.book &&
          _parseMinutes(_bookPageController.text) == previous.book) {
        _bookPageController.text = next.book.toString();
      }
      if (previous.manga != next.manga &&
          _parseMinutes(_mangaChapterController.text) == previous.manga) {
        _mangaChapterController.text = next.manga.toString();
      }
    });

    return SettingsTabLayout(
      embedded: widget.embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.settingsModal.reading.title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: theme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t.settingsModal.reading.description,
            style: TextStyle(fontSize: 12, height: 1.4, color: theme.textMuted),
          ),
          const SizedBox(height: Workspace.group),

          _buildSpeedRow(
            id: 'book-reading-speed',
            theme: theme,
            title: t.settingsModal.reading.bookPageMinutes,
            caption: t.settingsModal.reading.bookPageMinutesCaption,
            controller: _bookPageController,
            suffixText: t.settingsModal.reading.bookPageMinutesUnit,
            min: 0.2,
            max: 10.0,
            step: 0.1,
            defaultValue: defaultBookPageMinutes,
            presets: const [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 5.0],
          ),
          Divider(color: theme.borderSubtle, height: 24),

          _buildSpeedRow(
            id: 'manga-reading-speed',
            theme: theme,
            title: t.settingsModal.reading.mangaChapterMinutes,
            caption: t.settingsModal.reading.mangaChapterMinutesCaption,
            controller: _mangaChapterController,
            suffixText: t.settingsModal.reading.mangaChapterMinutesUnit,
            min: 0.5,
            max: 30.0,
            step: 0.5,
            defaultValue: defaultMangaChapterMinutes,
            presets: const [1.0, 2.0, 4.0, 6.0, 8.0, 10.0, 15.0, 20.0],
          ),
          const SizedBox(height: Workspace.group),

          // Save Button
          Consumer(
            builder: (context, ref, _) {
              final saved = ref.watch(pace);
              return ListenableBuilder(
                listenable: _draft,
                builder: (context, _) {
                  final unchanged =
                      _parseMinutes(_bookPageController.text) == saved.book &&
                      _parseMinutes(_mangaChapterController.text) ==
                          saved.manga;
                  return ElevatedButton(
                    onPressed: _isSaving || unchanged
                        ? null
                        : () => _handleSave(t),
                    child: _isSaving
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.roles.onAccent,
                            ),
                          )
                        : Text(
                            t.settingsModal.reading.saveButton,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  double _parseOrDefault(String text, double fallback) {
    return _parseMinutes(text) ?? fallback;
  }

  double? _parseMinutes(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  void _setNumericValue(
    TextEditingController controller,
    double value,
    double min,
    double max,
  ) {
    final clamped = (value.clamp(min, max) * 10).round() / 10.0;
    controller.text = clamped.toStringAsFixed(1);
  }

  Widget _buildSpeedRow({
    required String id,
    required TsundokuTheme theme,
    required String title,
    required String caption,
    required TextEditingController controller,
    required String suffixText,
    required double min,
    required double max,
    required double step,
    required double defaultValue,
    required List<double> presets,
  }) {
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: theme.textPrimary,
          ),
        ),
        const SizedBox(height: Workspace.tight),
        Text(caption, style: TextStyle(fontSize: 12, color: theme.textMuted)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow =
              constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(14) * 38;
          final controls = ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final current = _parseOrDefault(value.text, defaultValue);
              return Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Workspace.related,
                runSpacing: Workspace.related,
                children: [
                  IconButton(
                    tooltip: ref.read(tProvider).appearance.decreaseValue,
                    icon: const Icon(
                      LucideIcons.minus,
                      size: Workspace.iconSmall,
                    ),
                    onPressed: () =>
                        _setNumericValue(controller, current - step, min, max),
                  ),
                  TsundokuTextField(
                    width: narrow ? 80 : 120,
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    textAlign: TextAlign.center,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  IconButton(
                    tooltip: ref.read(tProvider).appearance.increaseValue,
                    icon: const Icon(
                      LucideIcons.plus,
                      size: Workspace.iconSmall,
                    ),
                    onPressed: () =>
                        _setNumericValue(controller, current + step, min, max),
                  ),
                  TsundokuPopoverMenu<double>(
                    id: id,
                    label: title,
                    placement: PopoverPlacement.bottomEnd,
                    selected: current,
                    options: [
                      for (final preset in presets)
                        PopoverOption<double>(
                          value: preset,
                          label: '${preset.toStringAsFixed(1)} $suffixText',
                        ),
                    ],
                    onSelect: (picked) =>
                        _setNumericValue(controller, picked, min, max),
                    trigger: (context, ctx) => Container(
                      width: theme.target(context),
                      height: theme.target(context),
                      decoration: BoxDecoration(
                        color: theme.bgSurface,
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        border: Border.all(
                          color: ctx.isOpen
                              ? theme.roles.ring
                              : theme.borderStrong,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: Workspace.iconSmall,
                        color: theme.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    suffixText,
                    style: TextStyle(fontSize: 12, color: theme.textMuted),
                  ),
                ],
              );
            },
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 8), controls],
            );
          }
          return Row(
            children: [
              Expanded(child: label),
              const SizedBox(width: 16),
              Flexible(child: controls),
            ],
          );
        },
      ),
    );
  }
}
