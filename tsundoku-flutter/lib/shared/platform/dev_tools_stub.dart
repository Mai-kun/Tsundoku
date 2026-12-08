import 'package:material_ui/material_ui.dart';

/// Debug tool stub for platforms without native I/O support.
void ensureAppBindingInitialized() {
  WidgetsFlutterBinding.ensureInitialized();
}

/// No native Agentation overlay is available on this platform.
TransitionBuilder? buildDebugAgentationOverlay({bool mcpEnabled = true}) {
  return null;
}
