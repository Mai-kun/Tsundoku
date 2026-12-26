import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../shared/theme/tsundoku_theme.dart' show TsundokuPalette;
import '../../shared/theme/tsundoku_tokens.dart' show Workspace;
import '../../shared/ui/tsundoku_scroll.dart';
import '../layout/header.dart';

/// Keeps the sidebar in its own viewport when the detail columns fit side by side.
class DetailPageLayout extends StatelessWidget {
  const DetailPageLayout({
    super.key,
    required this.padding,
    this.header,
    this.back,
    this.hasShellBack = false,
    required this.sidebar,
    required this.content,
    this.contentScrollController,
  });

  static const sidebarWidth = 288.0;

  /// The sidebar owns the title only when it precedes the content.
  /// Use the available column width, including any navigation rail inset.
  static bool isStacked(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StackedDetails>() != null;

  final EdgeInsets padding;
  final Widget? header;
  final Widget? back;
  final bool hasShellBack;
  final Widget? sidebar;
  final Widget content;
  final SmoothScrollController? contentScrollController;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final sidebar = this.sidebar;
      // Shell history and this page share the same margins. The scrollbar
      // clearance belongs to detail content only.
      final hideBack =
          hasShellBack &&
          Header.hasRoomForHistory(
            context,
            constraints.maxWidth - padding.horizontal,
          );
      final localBack = hideBack ? null : back;
      final actions = <Widget>[?localBack, ?header];
      final navigation = actions.isEmpty
          ? null
          : Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.tight,
              children: actions,
            );
      final rightInset = switch (Theme.of(context).platform) {
        TargetPlatform.windows ||
        TargetPlatform.linux ||
        TargetPlatform.macOS => math.max(
          padding.right,
          TsundokuPalette.scrollbarContentInset,
        ),
        _ => padding.right,
      };
      // The shell has already reserved space for its navigation rail and
      // margins. Reserve room for one readable column beside the cover.
      // The hero and progress sections can reflow independently inside it.
      final remaining =
          constraints.maxWidth -
          padding.left -
          rightInset -
          sidebarWidth -
          Workspace.group;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final minimum = MediaQuery.sizeOf(context).width >= Workspace.desktop
          ? 400.0
          : 600.0;
      if (sidebar == null || remaining < minimum * scale) {
        final body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (navigation != null) ...[
              navigation,
              const SizedBox(height: Workspace.field),
            ],
            if (sidebar != null) ...[
              sidebar,
              const SizedBox(height: Workspace.group),
            ],
            content,
          ],
        );
        return TsundokuSmoothScrollView(
          controller: contentScrollController,
          padding: padding.copyWith(right: rightInset),
          child: sidebar == null ? body : _StackedDetails(child: body),
        );
      }

      final bottomPadding = EdgeInsets.only(bottom: padding.bottom);
      return Padding(
        padding: padding.copyWith(bottom: 0, right: 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (navigation != null)
              Padding(
                padding: EdgeInsets.only(
                  right: rightInset,
                  bottom: Workspace.field,
                ),
                child: navigation,
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Workspace.group,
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

class _StackedDetails extends InheritedWidget {
  const _StackedDetails({required super.child});

  @override
  bool updateShouldNotify(_StackedDetails oldWidget) => false;
}
