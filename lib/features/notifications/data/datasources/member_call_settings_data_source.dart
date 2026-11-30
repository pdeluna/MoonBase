/// Raw `bases/{baseId}/memberSettings/{uid}` reads and writes.
abstract class MemberCallSettingsDataSource {
  Stream<Map<String, dynamic>?> watch({
    required String baseId,
    required String uid,
  });

  Future<void> set({
    required String baseId,
    required String uid,
    required Map<String, Object?> data,
  });
}
