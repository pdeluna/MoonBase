import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/notifications/data/chat_mute_fields.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/chat_mute_settings.dart';

void main() {
  test('missing doc or field is not muted', () {
    expect(chatMuteSettingsFromDoc(null), ChatMuteSettings.none);
    expect(
      chatMuteSettingsFromDoc(<String, dynamic>{'callStartedMuted': true}),
      ChatMuteSettings.none,
    );
  });

  test('Timestamp and DateTime become mutedUntil', () {
    final DateTime until = DateTime.utc(2026, 6, 1, 15);
    expect(
      chatMuteSettingsFromDoc(<String, dynamic>{
        'chatMutedUntil': Timestamp.fromDate(until),
      }).mutedUntil?.millisecondsSinceEpoch,
      until.millisecondsSinceEpoch,
    );
    expect(
      chatMuteSettingsFromDoc(<String, dynamic>{
        'chatMutedUntil': until,
      }).mutedUntil,
      until,
    );
  });

  test('isActiveAt and isForever', () {
    final DateTime now = DateTime.utc(2026, 6, 1, 12);
    expect(
      ChatMuteSettings(mutedUntil: now.subtract(const Duration(hours: 1)))
          .isActiveAt(now),
      isFalse,
    );
    expect(
      ChatMuteSettings(mutedUntil: now.add(const Duration(hours: 1)))
          .isActiveAt(now),
      isTrue,
    );
    expect(
      ChatMuteSettings(mutedUntil: kChatMuteForever).isForever,
      isTrue,
    );
    expect(
      ChatMuteSettings(mutedUntil: kChatMuteForever).isActiveAt(now),
      isTrue,
    );
  });
}
