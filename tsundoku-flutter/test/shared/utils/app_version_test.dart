import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/utils/app_version.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'startup uses runner metadata instead of a cached backend version',
    () async {
      SharedPreferences.setMockInitialValues({
        'tsundoku_last_known_app_version': '0.10.0',
      });
      PackageInfo.setMockInitialValues(
        appName: 'Tsundoku',
        packageName: 'tsundoku_flutter',
        version: '0.9.0',
        buildNumber: '1',
        buildSignature: '',
      );

      expect(await resolveInitialAppVersion(), '0.9.0');
    },
  );
}
