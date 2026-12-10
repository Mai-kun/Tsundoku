import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_tokens.dart';

/// A compact tab for switching content inside a detail synopsis.
class DetailSynopsisTab extends StatelessWidget {
  const DetailSynopsisTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  static ButtonStyle buttonStyle(
    TsundokuTheme theme, {
    bool selected = false,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) => TextButton.styleFrom(
    foregroundColor: selected ? theme.textPrimary : theme.textMuted,
    backgroundColor: Colors.transparent,
    overlayColor: theme.textMuted,
    splashFactory: NoSplash.splashFactory,
    padding: padding,
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: TextStyle(
      fontFamily: 'Inter',
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: 12,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Semantics(
      selected: selected,
      child: TextButton(
        style: buttonStyle(theme, selected: selected),
        onPressed: onPressed,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? theme.accentSoft : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }
}
