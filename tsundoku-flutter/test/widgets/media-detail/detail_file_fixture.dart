import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';

/// File dialogs and image clipboard stay entirely in memory.
class DetailFileFixture extends Fake implements PlatformService {
  DetailFileFixture() {
    final previous = platformService;
    addTearDown(() => platformService = previous);
    platformService = this;
  }

  String? nextName;
  int picks = 0;
  int pastes = 0;
  String? savedName;
  Uint8List? savedBytes;

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    picks++;
    final name = nextName;
    return name == null
        ? null
        : (name: name, bytes: Uint8List.fromList([7, 9, 3]));
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async {
    pastes++;
    return (bytes: Uint8List.fromList([1, 2]), mimeType: 'image/jpeg');
  }

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    savedName = suggestedName;
    savedBytes = bytes;
  }
}
