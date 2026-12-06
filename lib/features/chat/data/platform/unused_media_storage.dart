import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Satisfies [SendMessage]'s required storage ctor args for text-only sends.
///
/// Any call is a bug: quick reply never uploads media.
class UnusedMediaStorage implements MediaStorage {
  const UnusedMediaStorage();

  Never _unused(String method) {
    throw UnsupportedError('UnusedMediaStorage.$method for text-only send');
  }

  @override
  Future<String> putBytes({
    required String key,
    required List<int> bytes,
    required String mimeType,
  }) =>
      _unused('putBytes');

  @override
  Future<String> putFile({
    required String key,
    required String filePath,
    required String mimeType,
  }) =>
      _unused('putFile');

  @override
  Future<String> resolveUri(String key) => _unused('resolveUri');

  @override
  String? posterKeyFor(String videoKey) => null;

  @override
  Future<void> delete(String key) => _unused('delete');
}
