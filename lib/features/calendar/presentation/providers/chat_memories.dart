import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/viewmodels/calendar_home_vm.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_feed.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Consecutive persisted photo/video messages on one local day by one author.
///
/// [media] keeps send order.
@immutable
class DayShare {
  const DayShare({required this.author, required this.media});

  final UserId author;
  final List<MediaRef> media;
}

/// Chat photos and videos for the selected base, one list of shares per local
/// day.
///
/// Shares are oldest first. Back-to-back photo/video messages from the same
/// person on that day are one share.
final chatMemoriesProvider = StreamProvider<Map<DayKey, List<DayShare>>>((ref) {
  final base = ref.watch(effectiveSelectedBaseProvider);
  if (base == null) {
    return Stream<Map<DayKey, List<DayShare>>>.value(const {});
  }
  return ref.watch(chatRepositoryProvider).streamMessages(base.id).map(_bucket);
});

Map<DayKey, List<DayShare>> _bucket(ChatFeed feed) {
  final items =
      <({int index, DateTime at, UserId author, List<MediaRef> media})>[];
  var index = 0;
  for (final message in feed.messages) {
    final order = index++;
    if (message.isPending) continue;
    // Photos and videos count as memories; other media types do not.
    final media = <MediaRef>[
      for (final item in message.media)
        if (item.type == MediaType.image || item.type == MediaType.video) item,
    ];
    if (media.isEmpty) continue;
    items.add((
      index: order,
      at: message.createdAt,
      author: message.userId,
      media: media,
    ));
  }
  items.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    if (byTime != 0) return byTime;
    return a.index.compareTo(b.index);
  });

  final grouped = <DayKey, List<DayShare>>{};
  for (final item in items) {
    final shares = grouped.putIfAbsent(
      DayKey.fromLocal(item.at),
      () => [],
    );
    if (shares.isNotEmpty && shares.last.author == item.author) {
      final last = shares.removeLast();
      shares.add(
        DayShare(
          author: last.author,
          media: [...last.media, ...item.media],
        ),
      );
    } else {
      shares.add(DayShare(author: item.author, media: item.media));
    }
  }
  return grouped;
}

/// Today's stories, then each share's media. [shares] stays in the order
/// given. Pass an empty [stories] list on any day that is not today.
List<MediaRef> dayGallery({
  required List<MediaRef> stories,
  required List<DayShare> shares,
}) =>
    [
      ...stories,
      for (final share in shares) ...share.media,
    ];
