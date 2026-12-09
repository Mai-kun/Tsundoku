import 'dart:io';

import 'package:nativeapi/nativeapi.dart' as nativeapi;

Future<void> setAppIcon(String icon) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return;
  final asset = switch ((Platform.operatingSystem, icon == 'alt')) {
    ('windows', true) => 'web/icons/alt.ico',
    ('windows', false) => 'windows/runner/resources/app_icon.ico',
    ('linux', true) => 'assets/images/alt.png',
    ('linux', false) => 'assets/images/default.png',
    _ => null,
  };
  if (asset == null) return;

  final executableDirectory = File(Platform.resolvedExecutable).parent.uri;
  final iconPath = executableDirectory.resolve('data/flutter_assets/$asset');
  nativeapi.Application.instance.setIcon(iconPath.toFilePath());
}
