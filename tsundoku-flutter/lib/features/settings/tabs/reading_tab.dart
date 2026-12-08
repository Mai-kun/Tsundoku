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

import '../../../shared/api/api.dart' show errorMessage;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/ui/toast.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import '../../../shared/utils/ui_settings.dart';

class ReadingTab extends ConsumerStatefulWidget {
  const ReadingTab({super.key});

  @override
  ConsumerState<ReadingTab> createState() => _ReadingTabState();
}

class _ReadingTabState extends ConsumerState<ReadingTab> {
  late final TextEditingController _bookPageController;
  late final TextEditingController _mangaChapterController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final uiSettings = ref.read(uiSettingsProvider);
    _bookPageController = TextEditingController(text: uiSettings.bookPageMinutes.toString());
    _mangaChapterController = TextEditingController(text: uiSettings.mangaChapterMinutes.toString());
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
    ref.read(toastStoreProvider.notifier).show(
          ToastOptions(title: title, description: description, type: type),
        );
  }

  Future<void> _handleSave(Translations t) async {
    if (_isSaving) return;

    final bookMin = double.tryParse(_bookPageController.text.trim().replaceAll(',', '.'));
    final mangaMin = double.tryParse(_mangaChapterController.text.trim().replaceAll(',', '.'));

    if (bookMin == null || !bookMin.isFinite || bookMin < 0.2 || bookMin > 10.0) {
      _toast(
        title: t.settingsModal.reading.bookSpeedValidation,
        description: t.toast.descValidation,
        type: ToastType.error,
      );
      return;
    }

    if (mangaMin == null || !mangaMin.isFinite || mangaMin < 0.5 || mangaMin > 30.0) {
      _toast(
        title: t.settingsModal.reading.mangaSpeedValidation,
        description: t.toast.descValidation,
        type: ToastType.error,
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref.read(uiSettingsProvider.notifier).setReadingSpeed(bookMin, mangaMin);
      _toast(
        title: t.settingsModal.reading.savedToast,
        description: t.toast.descSaved,
        type: ToastType.success,
      );
    } catch (e) {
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

    return TsundokuSmoothScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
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
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: theme.textMuted,
                ),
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
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _isSaving ? null : () => _handleSave(t),
                child: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        t.settingsModal.reading.saveButton,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _parseOrDefault(String text, double fallback) {
    return double.tryParse(text.trim().replaceAll(',', '.')) ?? fallback;
  }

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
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
                Text(
                  caption,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          ValueListenableBuilder<TextEditingValue>(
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
                    width: 120,
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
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
                  const SizedBox(width: 10),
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
          ),
        ],
      ),
    );
  }
}
