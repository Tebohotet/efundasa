/// Web: lessons are not saved as files (the browser has no app folder we can use).
/// Text lessons still work offline through the Firestore cache.
class OfflineFiles {
  static const bool supported = false;

  Future<String?> localPath(String orgId, String courseId, String storagePath) async => null;

  Future<String> download(
    String url,
    String orgId,
    String courseId,
    String storagePath, {
    void Function(double progress)? onProgress,
  }) =>
      throw UnsupportedError('Saving lessons for offline use is not available in the browser.');

  Future<void> remove(String orgId, String courseId, String storagePath) async {}
}
