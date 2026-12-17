import 'package:flutter/services.dart';

/// How many mention uids one message may store.
const int kMaxMentionUids = 20;

/// A base member the composer can insert, named as the bubble will show them.
class MentionCandidate {
  const MentionCandidate({required this.uid, required this.nickname});

  final String uid;
  final String nickname;
}

/// The `@` the caret is inside, and the text typed after it.
class MentionQuery {
  const MentionQuery({required this.at, required this.text});

  /// Index of `@` in the composer text.
  final int at;

  /// Characters between `@` and the caret. May be empty.
  final String text;
}

/// Profile nickname when it has loaded; otherwise the members-doc nickname.
String mentionDisplayName({
  required String? profileNickname,
  required String memberNickname,
}) {
  final profile = profileNickname?.trim() ?? '';
  if (profile.isNotEmpty) return profile;
  return memberNickname;
}

final RegExp _nicknameChar = RegExp(r'[A-Za-z0-9 _.\-]');

bool _boundaryBefore(String text, int at) {
  if (at == 0) return true;
  final ch = text[at - 1];
  return ch == ' ' || ch == '\n' || ch == '\t';
}

/// Space ends a token. So does punctuation. Another nickname character does not.
bool _boundaryAfter(String text, int end) {
  if (end >= text.length) return true;
  final ch = text[end];
  if (ch == ' ' || ch == '\n' || ch == '\t') return true;
  return !_nicknameChar.hasMatch(ch);
}

/// The mention being typed at [selection], or null when the caret is not in one.
///
/// `@` must start the text or follow whitespace, so an email address is not a
/// mention. The query allows the nickname characters, including spaces.
MentionQuery? activeMentionQuery(String text, TextSelection selection) {
  if (!selection.isCollapsed) return null;
  final caret = selection.baseOffset;
  if (caret < 0 || caret > text.length) return null;
  for (var i = caret - 1; i >= 0; i--) {
    final ch = text[i];
    if (ch == '@') {
      if (!_boundaryBefore(text, i)) return null;
      final query = text.substring(i + 1, caret);
      if (query.length > 24) return null;
      if (query.isNotEmpty && !_nicknameChar.hasMatch(query[0])) return null;
      for (final c in query.split('')) {
        if (!_nicknameChar.hasMatch(c)) return null;
      }
      return MentionQuery(at: i, text: query);
    }
    if (!_nicknameChar.hasMatch(ch)) return null;
  }
  return null;
}

/// Replaces the in-progress `@query` with `@nickname ` and returns the new caret.
({String text, int caret}) insertMention({
  required String text,
  required int at,
  required int caret,
  required String nickname,
}) {
  final insertion = '@$nickname ';
  return (
    text: text.replaceRange(at, caret, insertion),
    caret: at + insertion.length,
  );
}

/// A `@Nickname` span that belongs to [uid]. [end] is exclusive.
class MentionSpan {
  const MentionSpan(
      {required this.start, required this.end, required this.uid});

  final int start;
  final int end;
  final String uid;
}

/// Uids from [picked], in pick order, whose current `@Nickname` is still a
/// token in [text]. Longer nicknames claim their span first, so `@Ann Smith`
/// does not also count as `@Ann`. Duplicates collapse. At most
/// [kMaxMentionUids].
List<String> mentionUidsInText({
  required String text,
  required List<MentionCandidate> picked,
}) {
  final spans = mentionSpans(text: text, mentions: picked);
  final found = {for (final span in spans) span.uid};
  final ordered = <String>[];
  for (final candidate in picked) {
    if (!found.contains(candidate.uid) || ordered.contains(candidate.uid)) {
      continue;
    }
    ordered.add(candidate.uid);
    if (ordered.length == kMaxMentionUids) break;
  }
  return ordered;
}

/// Non-overlapping `@Nickname` spans. Longer nicknames win.
List<MentionSpan> mentionSpans({
  required String text,
  required List<MentionCandidate> mentions,
}) {
  if (text.isEmpty || mentions.isEmpty) return const [];
  final byLength = [...mentions]
    ..sort((a, b) => b.nickname.length.compareTo(a.nickname.length));
  final taken = <(int, int)>[];
  final spans = <MentionSpan>[];
  for (final candidate in byLength) {
    final nickname = candidate.nickname;
    if (nickname.isEmpty) continue;
    final token = '@$nickname';
    var from = 0;
    while (from < text.length) {
      final start = text.indexOf(token, from);
      if (start < 0) break;
      final end = start + token.length;
      final overlaps = taken.any((span) => start < span.$2 && end > span.$1);
      if (_boundaryBefore(text, start) &&
          _boundaryAfter(text, end) &&
          !overlaps) {
        taken.add((start, end));
        spans.add(MentionSpan(start: start, end: end, uid: candidate.uid));
      }
      from = start + 1;
    }
  }
  spans.sort((a, b) => a.start.compareTo(b.start));
  return spans;
}
