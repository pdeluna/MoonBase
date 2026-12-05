import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/media/data/firebase_storage_path.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

void main() {
  const uuid = '550e8400-e29b-41d4-a716-446655440000';

  group('storagePathFor', () {
    test('builds locked bases/{baseId}/media/{uuid}.jpg shape by default', () {
      expect(
        storagePathFor(baseId: 'base1'.bid, uuid: uuid),
        'bases/base1/media/$uuid.jpg',
      );
    });

    test('builds .mp4 leaf for MediaType.video', () {
      expect(
        storagePathFor(
          baseId: 'base1'.bid,
          uuid: uuid,
          type: MediaType.video,
        ),
        'bases/base1/media/$uuid.mp4',
      );
    });

    test('isFirebaseStoragePathForBase accepts this-base uuid.jpg and .mp4',
        () {
      final jpg = storagePathFor(baseId: 'base1'.bid, uuid: uuid);
      final mp4 = storagePathFor(
        baseId: 'base1'.bid,
        uuid: uuid,
        type: MediaType.video,
      );
      expect(isFirebaseStoragePathForBase(jpg, 'base1'.bid), isTrue);
      expect(isFirebaseStoragePathForBase(mp4, 'base1'.bid), isTrue);
      expect(isFirebaseStoragePathForBase(jpg, 'other'.bid), isFalse);
      expect(isFirebaseStoragePathForBase('base1/$uuid.jpg', 'base1'.bid),
          isFalse);
      expect(
        isFirebaseStoragePathForBase(
            'bases/base1/media/not-a-uuid.jpg', 'base1'.bid),
        isFalse,
      );
      expect(
        isFirebaseStoragePathForBase(
            'bases/base1/media/$uuid.png', 'base1'.bid),
        isFalse,
      );
    });

    test('mediaUuidFromStoragePath reads leaf uuid for jpg and mp4', () {
      final jpg = storagePathFor(baseId: 'base1'.bid, uuid: uuid);
      final mp4 = storagePathFor(
        baseId: 'base1'.bid,
        uuid: uuid,
        type: MediaType.video,
      );
      expect(mediaUuidFromStoragePath(jpg), uuid);
      expect(mediaUuidFromStoragePath(mp4), uuid);
      expect(
          mediaUuidFromStoragePath('bases/base1/media/not-a-uuid.jpg'), isNull);
    });

    test('mediaTypeFromStoragePath follows the leaf extension', () {
      expect(
        mediaTypeFromStoragePath('bases/base1/media/$uuid.jpg'),
        MediaType.image,
      );
      expect(
        mediaTypeFromStoragePath('bases/base1/media/$uuid.mp4'),
        MediaType.video,
      );
      expect(mediaTypeFromStoragePath('bases/base1/media/$uuid.png'), isNull);
    });
  });

  group('cloudStoragePathFromKey', () {
    test('rewrites local image <baseId>/<uuid>.<ext> to .jpg cloud path', () {
      expect(
        cloudStoragePathFromKey('base1/$uuid.jpg'),
        'bases/base1/media/$uuid.jpg',
      );
      expect(
        cloudStoragePathFromKey('base1/$uuid.png'),
        'bases/base1/media/$uuid.jpg',
      );
      expect(
        cloudStoragePathFromKey('base1/$uuid.heic'),
        'bases/base1/media/$uuid.jpg',
      );
    });

    test('rewrites local video exts to .mp4 cloud path', () {
      expect(
        cloudStoragePathFromKey('base1/$uuid.mp4'),
        'bases/base1/media/$uuid.mp4',
      );
      expect(
        cloudStoragePathFromKey('base1/$uuid.mov'),
        'bases/base1/media/$uuid.mp4',
      );
    });

    test('accepts already-canonical cloud paths', () {
      const jpg = 'bases/base1/media/$uuid.jpg';
      const mp4 = 'bases/base1/media/$uuid.mp4';
      expect(cloudStoragePathFromKey(jpg), jpg);
      expect(cloudStoragePathFromKey(mp4), mp4);
    });

    test('rejects empty, absolute, traversal, nested, poster, bad leaf', () {
      final bad = <String>[
        '',
        '/base1/$uuid.jpg',
        'base1/../$uuid.jpg',
        'base1/sub/$uuid.jpg',
        'base1/$uuid.thumb.jpg',
        'base1/not-a-uuid.jpg',
        'bases/base1/media/',
        'bases/base1/media/$uuid.png',
        'bases/other/media/$uuid.jpg'.replaceFirst('other', 'x/y'),
        'x/bases/base1/media/$uuid.jpg',
      ];
      for (final key in bad) {
        expect(
          () => cloudStoragePathFromKey(key),
          throwsA(isA<ValidationFailure>()),
          reason: 'expected ValidationFailure for "$key"',
        );
      }
    });
  });
}
