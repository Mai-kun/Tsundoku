/// Local settings mirror contract. A null path means that the platform
/// synchronizes through the server only.
library;

abstract interface class SettingsJsoncFileStore {
  /// Resolved mirror path, or null on unsupported platforms.
  String? get path;

  Future<String?> read();

  /// Returns false if the write failed. Settings stay in memory and
  /// preferences.
  Future<bool> write(String content);
}
