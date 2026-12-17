import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';

void main() {
  const bob = MentionCandidate(uid: 'bob', nickname: 'Bob');
  const cara = MentionCandidate(uid: 'cara', nickname: 'Cara Jones');

  test('keeps a token that is still there and drops one that was deleted', () {
    expect(
      mentionUidsInText(
        text: 'hi @Bob',
        picked: const [bob, cara],
      ),
      ['bob'],
    );
    expect(
      mentionUidsInText(text: 'hi', picked: const [bob]),
      isEmpty,
    );
  });

  test('a longer nickname wins over its prefix, in pick order, capped at 20',
      () {
    final picked = [
      bob,
      cara,
      for (var i = 0; i < 20; i++)
        MentionCandidate(uid: 'u$i', nickname: 'Name$i'),
    ];
    final text = [
      '@Cara Jones',
      for (var i = 0; i < 20; i++) '@Name$i',
    ].join(' ');
    final ids = mentionUidsInText(text: text, picked: picked);
    expect(ids.first, 'cara');
    expect(ids, isNot(contains('bob')));
    expect(ids, hasLength(20));
    expect(ids, isNot(contains('u19')));
  });

  test('the query is the nickname being typed, and an email is not one', () {
    expect(
      activeMentionQuery('hi @Ca', const TextSelection.collapsed(offset: 6)),
      isA<MentionQuery>().having((q) => q.text, 'text', 'Ca'),
    );
    expect(
      activeMentionQuery(
        'a@b.com',
        const TextSelection.collapsed(offset: 7),
      ),
      isNull,
    );
  });

  test('insert writes @Nickname and a trailing space', () {
    final next = insertMention(
      text: 'hi @Ca',
      at: 3,
      caret: 6,
      nickname: 'Cara Jones',
    );
    expect(next.text, 'hi @Cara Jones ');
    expect(next.caret, next.text.length);
  });
}
