import 'dart:io';

import 'package:flutter/foundation.dart';
// Flutter Agentation uses legacy Material widgets. The debug overlay supplies
// their theme and localizations over the material_ui app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy_material;
import 'package:flutter_agentation/flutter_agentation.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/media-card/media_card.dart';
import '../ui/button.dart';
import '../ui/popover_menu.dart';
import '../ui/segmented_control.dart';
import '../ui/text_field.dart';

/// Identifies custom Tsundoku controls for Marionette's interactive element
/// listing.
@visibleForTesting
bool isTsundokuInteractiveElement(Element element) {
  final Widget widget = element.widget;
  return widget is TsundokuButton ||
      widget is TsundokuSelect ||
      widget is TsundokuPopoverMenu ||
      widget is TsundokuTextField ||
      widget is TsundokuSegmentedControl ||
      widget is MediaCard;
}

/// Extracts the readable label of a Tsundoku control for Marionette.
@visibleForTesting
String? extractTsundokuElementText(Element element) {
  final Widget widget = element.widget;
  if (widget is TsundokuSelect) {
    final String? selected = widget.options
        .where((o) => o.value == widget.value)
        .map((o) => o.label)
        .firstOrNull;
    return widget.label ??
        selected ??
        (widget.placeholder.isNotEmpty ? widget.placeholder : null);
  }
  if (widget is TsundokuPopoverMenu) {
    return widget.label.isNotEmpty ? widget.label : null;
  }
  if (widget is TsundokuTextField) {
    final String? ctrlText = widget.controller?.text;
    if (ctrlText != null && ctrlText.isNotEmpty) return ctrlText;
    return widget.initialValue;
  }
  if (widget is MediaCard) {
    return widget.props.item.title;
  }
  return null;
}

/// Registers Tsundoku controls with Marionette.
@visibleForTesting
MarionetteConfiguration buildTsundokuMarionetteConfiguration() {
  return const MarionetteConfiguration(
    isInteractiveElement: isTsundokuInteractiveElement,
    extractText: extractTsundokuElementText,
  );
}

/// Uses MarionetteBinding in desktop debug builds and WidgetsFlutterBinding
/// elsewhere.
void ensureAppBindingInitialized() {
  if (kDebugMode &&
      (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    MarionetteBinding.ensureInitialized(
      buildTsundokuMarionetteConfiguration(),
    );
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
}

/// Builds the Agentation overlay with the legacy Material dependencies
/// required by its input widgets. Returns null outside debug builds.
TransitionBuilder? buildDebugAgentationOverlay({bool mcpEnabled = true}) {
  if (!kDebugMode) return null;
  final agentationBuilder = FlutterAgentation.builder(
    appName: 'Tsundoku',
    debugOnly: true,
    mcpEnabled: mcpEnabled,
    mcpPort: 4747,
    initialToolbarMinimized: true,
  );
  return (BuildContext context, Widget? child) {
    return Localizations.override(
      context: context,
      delegates: const <LocalizationsDelegate<dynamic>>[
        legacy_material.DefaultMaterialLocalizations.delegate,
      ],
      child: legacy_material.Theme(
        data: legacy_material.ThemeData.dark(),
        child: legacy_material.Material(
          type: legacy_material.MaterialType.transparency,
          child: Builder(
            builder: (ctx) => agentationBuilder(ctx, child),
          ),
        ),
      ),
    );
  };
}
