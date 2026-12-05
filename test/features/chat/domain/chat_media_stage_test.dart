import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_media_policy.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

MediaRef _photo(String id) => MediaRef(
      id: MediaId(id),
      type: MediaType.image,
      storageKey: 'b1/$id.jpg',
    );

MediaRef _video(String id) => MediaRef(
      id: MediaId(id),
      type: MediaType.video,
      storageKey: 'b1/$id.mp4',
    );

void main() {
  test('staging a video while photos are staged replaces them and snacks', () {
    final photos = [_photo('a'), _photo('b')];
    final video = _video('v1');

    final result = stageExclusiveChatMedia(
      current: photos,
      picked: [video],
    );

    expect(result.next, [video]);
    expect(result.dropped, photos);
    expect(result.showAloneSnack, isTrue);
    expect(ChatMediaPolicy.videoAloneSnack, 'A video is sent on its own.');
  });

  test('staging photos while a video is staged replaces it and snacks', () {
    final video = _video('v1');
    final photo = _photo('a');

    final result = stageExclusiveChatMedia(
      current: [video],
      picked: [photo],
    );

    expect(result.next, [photo]);
    expect(result.dropped, [video]);
    expect(result.showAloneSnack, isTrue);
  });

  test('staging photos onto photos appends without snack', () {
    final a = _photo('a');
    final b = _photo('b');

    final result = stageExclusiveChatMedia(
      current: [a],
      picked: [b],
    );

    expect(result.next, [a, b]);
    expect(result.dropped, isEmpty);
    expect(result.showAloneSnack, isFalse);
  });
}
