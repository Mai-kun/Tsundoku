/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte` (Tab: "import").
///
library;

import 'package:material_ui/material_ui.dart';

import '../../import-media/import_panel.dart';
import '../settings_layout.dart';

class ImportTab extends StatelessWidget {
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final ValueChanged<String>? onNavigateToMedia;
  final VoidCallback? onClose;
  final bool embedded;
  final String? initialProviderId;

  const ImportTab({
    super.key,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onNavigateToMedia,
    this.onClose,
    this.embedded = false,
    this.initialProviderId,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsTabLayout(
      embedded: embedded,
      child: ImportPanel(
        initialProviderId: initialProviderId,
        onImportCompleted: onImportCompleted,
        onNavigateToList: (listId) {
          onClose?.call();
          onNavigateToList?.call(listId);
        },
        onNavigateToMedia: (mediaId) {
          onClose?.call();
          onNavigateToMedia?.call(mediaId);
        },
        showCloseButton: false,
      ),
    );
  }
}
