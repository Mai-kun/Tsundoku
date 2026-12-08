/// Wraps MediaCoverPlaceholder with its default label unless a caller supplies one.
library;

import 'package:material_ui/material_ui.dart';

import '../../../shared/ui/media_cover_placeholder.dart';

class Placeholder404 extends StatelessWidget {
  final String? label;

  const Placeholder404({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    return MediaCoverPlaceholder(label: label);
  }
}
