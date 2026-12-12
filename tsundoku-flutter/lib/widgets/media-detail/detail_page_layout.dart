import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_theme.dart' show TsundokuPalette;
import '../../shared/ui/tsundoku_scroll.dart';

/// Keeps the sidebar in its own viewport when the detail columns fit side by side.
class DetailPageLayout extends StatelessWidget {
  const DetailPageLayout({
    super.key,
    required this.padding,
    required this.header,
    required this.sidebar,
    required this.content,
    this.contentScrollController,
  });

  static const sidebarWidth = 288.0;

  final EdgeInsets padding;
  final Widget header;
  final Widget? sidebar;
  final Widget content;
  final SmoothScrollController? contentScrollController;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final sidebar = this.sidebar;
      final rightInset = math.max(
        padding.right,
        TsundokuPalette.scrollbarContentInset,
      );
      if (sidebar == null ||
          constraints.maxWidth - padding.left - rightInset < 1024) {
        return TsundokuSmoothScrollView(
          controller: contentScrollController,
          padding: padding.copyWith(right: rightInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: 20),
              if (sidebar != null) ...[sidebar, const SizedBox(height: 24)],
              content,
            ],
          ),
        );
      }

      final bottomPadding = EdgeInsets.only(bottom: padding.bottom);
      return Padding(
        padding: padding.copyWith(bottom: 0, right: 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(right: rightInset),
              child: header,
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24,
                children: [
                  SizedBox(
                    width: sidebarWidth,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: TsundokuSmoothScrollView(
                        padding: bottomPadding,
                        child: sidebar,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TsundokuSmoothScrollView(
                      controller: contentScrollController,
                      padding: bottomPadding.copyWith(right: rightInset),
                      child: content,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
