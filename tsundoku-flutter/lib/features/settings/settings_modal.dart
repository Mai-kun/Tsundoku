import 'package:material_ui/material_ui.dart';

import '../../shared/ui/modal.dart';
import '../../views/settings_view.dart';

class SettingsModal extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final void Function(String sourceId, String? type)? onTestSearch;
  final bool embedded;
  final SettingsTab initialTab;

  const SettingsModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onTestSearch,
    this.embedded = false,
    this.initialTab = SettingsTab.appearance,
  });

  @override
  Widget build(BuildContext context) {
    if (!embedded && !isOpen) return const SizedBox.shrink();

    final content = SettingsView(
      initialTab: initialTab,
      onImportCompleted: onImportCompleted,
      onNavigateToList: onNavigateToList,
      onTestSearch: onTestSearch,
      onClose: embedded ? null : onClose,
    );

    if (embedded) return content;

    return TsundokuModal(
      isOpen: isOpen,
      onClose: onClose,
      size: ModalSize.xl,
      contentPadding: EdgeInsets.zero,
      child: content,
    );
  }
}
