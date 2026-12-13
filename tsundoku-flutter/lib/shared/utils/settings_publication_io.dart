import 'dart:io';

/// Publish by rename on the destination filesystem. Never unlink the previous
/// file as a fallback, even if a Windows reader prevents replacement.
Future<void> publishSettingsFile(File file, String content) async {
  await file.parent.create(recursive: true);
  final staging = await file.parent.createTemp('.tsundoku-settings-');
  final temporary = File('${staging.path}/snapshot.tmp');
  try {
    await temporary.writeAsString(content, flush: true);
    await temporary.rename(file.path);
  } finally {
    try {
      if (await temporary.exists()) await temporary.delete();
      await staging.delete();
    } on FileSystemException {
      // A scanner can hold the staging directory after a successful rename.
    }
  }
}
