/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "reading").
///
/// Вкладка «Темп чтения»:
/// - Скорость чтения книг (мин/стр) в диапазоне 0.2 – 10.0 (дефолт 1.5)
/// - Скорость чтения манги (мин/гл) в диапазоне 0.5 – 30.0 (дефолт 6.0)
/// - Валидация и сохранение через `uiSettingsProvider.notifier.setReadingSpeed`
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
    final isRu = t.$meta.locale == AppLocale.ru;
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
          const SizedBox(height: 20),

          _buildSpeedRow(
            id: 'book-reading-speed',
            theme: theme,
            title: t.settingsModal.reading.bookPageMinutes,
            caption: isRu
                ? 'По умолчанию: 1.5 мин/стр. · Диапазон: 0.2–10.0'
                : 'Default: 1.5 min/p. · Range: 0.2–10.0',
            controller: _bookPageController,
            suffixText: isRu ? 'мин/стр.' : 'min/p.',
            min: 0.2,
            max: 10.0,
            step: 0.1,
            defaultValue: defaultBookPageMinutes,
            presets: const [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 5.0],
          ),
          const Divider(color: Color(0x14FFFFFF), height: 24),

          _buildSpeedRow(
            id: 'manga-reading-speed',
            theme: theme,
            title: t.settingsModal.reading.mangaChapterMinutes,
            caption: isRu
                ? 'По умолчанию: 6.0 мин/гл. · Диапазон: 0.5–30.0'
                : 'Default: 6.0 min/ch. · Range: 0.5–30.0',
            controller: _mangaChapterController,
            suffixText: isRu ? 'мин/гл.' : 'min/ch.',
            min: 0.5,
            max: 30.0,
            step: 0.5,
            defaultValue: defaultMangaChapterMinutes,
            presets: const [1.0, 2.0, 4.0, 6.0, 8.0, 10.0, 15.0, 20.0],
          ),
          const SizedBox(height: 20),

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
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _isSaving || unchanged
                        ? null
                        : () => _handleSave(t),
                    child: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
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

  Widget _buildStepButton({
    required IconData icon,
    required TsundokuTheme theme,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: 34,
      height: 36,
      child: Material(
        color: const Color(0xFF0F1219),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: theme.borderSubtle),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          hoverColor: Colors.white.withAlpha(12),
          child: Center(
            child: Icon(icon, size: 14, color: theme.textSecondary),
          ),
        ),
      ),
    );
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
        const SizedBox(height: 3),
        Text(caption, style: TextStyle(fontSize: 11.5, color: theme.textMuted)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 520;
          final controls = ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final current = _parseOrDefault(value.text, defaultValue);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildStepButton(
                    icon: LucideIcons.minus,
                    theme: theme,
                    onPressed: () =>
                        _setNumericValue(controller, current - step, min, max),
                  ),
                  const SizedBox(width: 6),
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
                  const SizedBox(width: 6),
                  _buildStepButton(
                    icon: LucideIcons.plus,
                    theme: theme,
                    onPressed: () =>
                        _setNumericValue(controller, current + step, min, max),
                  ),
                  const SizedBox(width: 6),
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
                      width: 34,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1219),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: ctx.isOpen ? theme.accent : theme.borderSubtle,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: theme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 58,
                    child: Text(
                      suffixText,
                      style: TextStyle(fontSize: 12, color: theme.textMuted),
                    ),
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
              controls,
            ],
          );
        },
      ),
    );
  }
}
