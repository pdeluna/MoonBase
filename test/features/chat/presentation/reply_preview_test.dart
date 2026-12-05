import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/reply_preview.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

Message _msg({
  String content = '',
  List<MediaRef> media = const [],
  ChatGame? game,
}) =>
    Message(
      id: const MessageId('m1'),
      baseId: const BaseId('b1'),
      userId: const UserId('u1'),
      content: content,
      createdAt: DateTime.utc(2026, 9, 27),
      media: media,
      game: game,
    );

void main() {
  test('missing original → deleted copy', () {
    expect(replyBodyPreview(null), 'Original message was deleted');
  });

  test('first line of text', () {
    expect(
      replyBodyPreview(_msg(content: 'hello\nworld')),
      'hello',
    );
  });

  test('photo / video / game labels when there is no text', () {
    expect(
      replyBodyPreview(_msg(media: [
        const MediaRef(
          id: MediaId('p'),
          type: MediaType.image,
          storageKey: 'b1/p.jpg',
        ),
      ])),
      'Photo',
    );
    expect(
      replyBodyPreview(_msg(media: [
        const MediaRef(
          id: MediaId('v'),
          type: MediaType.video,
          storageKey: 'b1/v.mp4',
        ),
      ])),
      'Video',
    );
    expect(
      replyBodyPreview(_msg(
        game: const CoinFlipGame(
          source: GameSource.local,
          face: CoinFace.heads,
        ),
      )),
      'Game',
    );
  });
}
