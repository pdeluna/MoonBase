import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_gallery.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

Message _message(
  String id,
  DateTime at, {
  List<MediaRef> media = const [],
  SyncStatus status = SyncStatus.synced,
}) =>
    Message(
      id: id.mid,
      baseId: 'b1'.bid,
      userId: 'u1'.uid,
      content: '',
      createdAt: at,
      media: media,
      syncStatus: status,
    );

MediaRef _photo(String id) => MediaRef(
      id: MediaId(id),
      type: MediaType.image,
      storageKey: '$id.jpg',
    );

void main() {
  test('gallery is oldest first, attachments in message order, pending out',
      () {
    final early = _message(
      'early',
      DateTime.utc(2026, 9, 1, 9),
      media: [_photo('a'), _photo('b')],
    );
    final pending = _message(
      'pending',
      DateTime.utc(2026, 9, 1, 10),
      media: [_photo('skip')],
      status: SyncStatus.localOnly,
    );
    final late = _message(
      'late',
      DateTime.utc(2026, 9, 1, 11),
      media: [
        MediaRef(
          id: const MediaId('clip'),
          type: MediaType.video,
          storageKey: 'clip.mp4',
        ),
      ],
    );
    final same = _message(
      'same',
      DateTime.utc(2026, 9, 1, 11),
      media: [_photo('tie')],
    );

    // Newest first, matching the chat screen. `same` is after `late` in
    // that list, so it was earlier in the stream.
    final gallery = chatGallery([late, same, pending, early]);

    expect(
      gallery.map((item) => item.id.value),
      ['a', 'b', 'tie', 'clip'],
    );
  });
}
