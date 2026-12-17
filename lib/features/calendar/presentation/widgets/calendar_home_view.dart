import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calendar/domain/entities/calendar_feed.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/calendar_span.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/controllers/calendar_controller.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/calendar_home_vm_provider.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/viewmodels/calendar_home_vm.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/chat_memories.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/providers/stories_seam.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/bases_unreachable_view.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/cached_events_banner.dart';
import 'package:moonbase_skeleton/features/calendar/domain/entities/calendar_event.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_grid.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_home_actions.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_loading_skeleton.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/calendar_tokens.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/date_heading.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/day_agenda.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/no_base_view.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/shared_today_section.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/stories_heading.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/week_strip.dart';
import 'package:moonbase_skeleton/features/calendar/presentation/widgets/window_label.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/presentation/providers/media_providers.dart';
import 'package:moonbase_skeleton/features/media/presentation/widgets/media_preview.dart';

/// Home tab body. Owns the no-base states (bug B-e), the date heading and
/// stories row, and the week/month grid. The span is ephemeral drawing
/// state — it does not write the window.
///
/// Subscribes the controller to the selected base via `ref.listen` and an
/// initial post-frame load, mirroring `ChatScreen`; a base switch cancels the
/// previous feed inside the controller.
class CalendarHomeView extends ConsumerStatefulWidget {
  const CalendarHomeView({super.key});

  static const storiesSlotKey = Key('calendar-stories-slot');
  static const truncatedCopy =
      'Too many events to show. Here are the first $kCalendarFeedLimit.';
  static const settingsUnavailableCopy =
      "Couldn't load calendar settings. Showing the usual days.";
  static const feedErrorCopy = 'Couldn\'t load events.';

  /// Soft fade. Height tracks the fade so month mode can fill the tab.
  static const spanDuration = Duration(milliseconds: 150);

  @override
  ConsumerState<CalendarHomeView> createState() => _CalendarHomeViewState();
}

class _CalendarHomeViewState extends ConsumerState<CalendarHomeView> {
  String? _loadedBaseId;
  CalendarDrawSpan _span = CalendarDrawSpan.week;

  /// Null follows today. Not persisted.
  DayKey? _selected;

  /// Null follows today's month. Paging leaves the selected day alone.
  DayKey? _month;

  void _syncController(Base? base) {
    final controller = ref.read(calendarControllerProvider.notifier);
    if (base == null) {
      if (_loadedBaseId != null) {
        _loadedBaseId = null;
        _selected = null;
        _month = null;
        controller.clear();
      }
      return;
    }
    if (_loadedBaseId != base.id.value) {
      _loadedBaseId = base.id.value;
      _selected = null;
      _month = null;
      controller.load(base.id.value);
    }
  }

  void _toggleSpan() {
    setState(() {
      _span = _span == CalendarDrawSpan.week
          ? CalendarDrawSpan.month
          : CalendarDrawSpan.week;
      _selected = null;
      _month = null;
    });
  }

  void _shiftMonth(int delta) {
    final current = _month ?? ref.read(calendarHomeVmProvider).todayKey;
    setState(() {
      _month = DayKey.fromLocal(
        DateTime(current.year, current.month + delta, 1),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Base?>(effectiveSelectedBaseProvider, (_, next) {
      _syncController(next);
    });
    final vm = ref.watch(calendarHomeVmProvider);

    // Initial load when the base is already selected on first build.
    final selected = vm.selectedBase;
    if (selected != null && _loadedBaseId != selected.id.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncController(ref.read(effectiveSelectedBaseProvider));
      });
    }

    switch (vm.basesState) {
      case CalendarBasesState.loading:
        return const CalendarLoadingSkeleton();
      case CalendarBasesState.unreachable:
        return BasesUnreachableView(
          onRetry: () => ref.invalidate(basesListProvider),
        );
      case CalendarBasesState.empty:
        return NoBaseView(hasBases: vm.hasBases);
      case CalendarBasesState.ready:
        return _ReadyBody(
          vm: vm,
          span: _span,
          selected: _selected ?? vm.todayKey,
          month: _month ?? vm.todayKey,
          onToggleSpan: _toggleSpan,
          onPreviousMonth: () => _shiftMonth(-1),
          onNextMonth: () => _shiftMonth(1),
          onSelectDay: (day) => setState(() => _selected = day),
        );
    }
  }
}

class _ReadyBody extends ConsumerWidget {
  const _ReadyBody({
    required this.vm,
    required this.span,
    required this.selected,
    required this.month,
    required this.onToggleSpan,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onSelectDay,
  });

  final CalendarHomeVM vm;
  final CalendarDrawSpan span;
  final DayKey selected;
  final DayKey month;
  final VoidCallback onToggleSpan;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DayKey> onSelectDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : CalendarHomeView.spanDuration;
    final showStories = span == CalendarDrawSpan.week;
    final l10n = MaterialLocalizations.of(context);
    final days = gridDays(
      span: span,
      sections: vm.sections,
      today: vm.todayKey,
      month: month,
      firstDayOfWeekIndex: l10n.firstDayOfWeekIndex,
    );

    return ColoredBox(
      color: CalendarTokens.of(context).canvas,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DateHeading(
              today: vm.todayKey,
              onShare: _onShare(ref, context),
            ),
            ExcludeSemantics(
              excluding: !showStories,
              child: ClipRect(
                child: AnimatedAlign(
                  key: CalendarHomeView.storiesSlotKey,
                  alignment: Alignment.topCenter,
                  heightFactor: showStories ? 1 : 0,
                  duration: duration,
                  curve: Curves.easeOut,
                  child: AnimatedOpacity(
                    opacity: showStories ? 1 : 0,
                    duration: duration,
                    curve: Curves.easeOut,
                    child: IgnorePointer(
                      ignoring: !showStories,
                      child: const StoriesHeading(),
                    ),
                  ),
                ),
              ),
            ),
            CalendarGridHeader(
              span: span,
              today: vm.todayKey,
              month: month,
              onToggleSpan: onToggleSpan,
              onPreviousMonth: onPreviousMonth,
              onNextMonth: onNextMonth,
            ),
            CachedEventsBanner(
              freshness: vm.freshness,
              hasEvents: vm.hasEvents,
            ),
            if (vm.settingsUnavailable)
              const _InfoStrip(
                text: CalendarHomeView.settingsUnavailableCopy,
              ),
            if (vm.isTruncated)
              const _InfoStrip(text: CalendarHomeView.truncatedCopy),
            _body(context, ref, days),
            WindowLabel(
              window: vm.settings.window,
              isOwner: vm.isOwner,
              onOpenSettings: () => showCalendarSettings(context, ref),
            ),
            const SizedBox(height: 88),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    List<CalendarGridDay> days,
  ) {
    final error = vm.feedError;
    if (error != null) {
      return SizedBox(
        height: 320,
        child: _FeedError(
          key: const ValueKey('calendar-feed-error'),
          error: error,
          onRetry: () => ref.read(calendarControllerProvider.notifier).reload(),
        ),
      );
    }
    // An empty block means "loaded, no events" — keep the skeleton until the
    // feed has emitted.
    if (vm.isFeedLoading) {
      return const SizedBox(
        height: 320,
        child: CalendarLoadingSkeleton(key: ValueKey('calendar-feed-loading')),
      );
    }
    final memoryDays = ref.watch(memoryDaysProvider);
    final photos = _photos(ref);
    final inWindow = isInWindow(vm, selected);
    final agenda = DayAgenda(
      day: selected,
      isToday: selected == vm.todayKey,
      events: inWindow ? _eventsOn(vm, selected) : const [],
      inWindow: inWindow,
      canAdd: canAddEventOn(vm, selected),
      onEventTap: (event) => showEventDetail(context, ref, event),
      onAdd: () => showEventEditor(context, ref, initialDay: selected),
    );
    if (span == CalendarDrawSpan.month) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CalendarGrid(
            days: days,
            selected: selected,
            memoryDays: memoryDays,
            onSelectDay: onSelectDay,
          ),
          if (photos != null) photos,
          agenda,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeekStrip(
          days: days,
          selected: selected,
          memoryDays: memoryDays,
          onSelect: onSelectDay,
        ),
        if (photos != null) photos,
        agenda,
      ],
    );
  }

  /// Today's stories, then each person's chat photos and videos, oldest share
  /// first.
  Widget? _photos(WidgetRef ref) {
    final isToday = selected == vm.todayKey;
    final stories = ref.watch(storiesHeadingProvider).asData?.value;
    final shares = ref.watch(chatMemoriesProvider).asData?.value[selected] ??
        const <DayShare>[];
    final storyTiles =
        isToday ? stories?.tiles ?? const <MediaRef>[] : const <MediaRef>[];
    if (storyTiles.isEmpty && shares.isEmpty) return null;

    return _DayPhotos(
      storyTiles: storyTiles,
      keptUntil: stories?.keptUntil,
      shares: shares,
      gallery: dayGallery(stories: storyTiles, shares: shares),
    );
  }
}

VoidCallback? _onShare(WidgetRef ref, BuildContext context) {
  final open = ref.watch(openStoryCaptureProvider);
  if (open == null) return null;
  return () => open(context);
}

List<CalendarEvent> _eventsOn(CalendarHomeVM vm, DayKey day) {
  for (final section in vm.sections) {
    if (section.day == day) return section.events;
  }
  return const [];
}

class _FeedError extends StatelessWidget {
  const _FeedError({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final err = error;
    final detail = err is Failure ? err.message : null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: scheme.error),
            const SizedBox(height: 16),
            Text(
              CalendarHomeView.feedErrorCopy,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoStrip extends StatelessWidget {
  const _InfoStrip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 20,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onTertiaryContainer,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Select mode for one day's tiles. Saves run one at a time; Cancel
/// finishes the current item and skips the rest.
class _DayPhotos extends ConsumerStatefulWidget {
  const _DayPhotos({
    required this.storyTiles,
    required this.keptUntil,
    required this.shares,
    required this.gallery,
  });

  final List<MediaRef> storyTiles;
  final DateTime? keptUntil;
  final List<DayShare> shares;
  final List<MediaRef> gallery;

  @override
  ConsumerState<_DayPhotos> createState() => _DayPhotosState();
}

class _DayPhotosState extends ConsumerState<_DayPhotos> {
  var _selecting = false;
  var _saving = false;
  var _cancel = false;
  final _picked = <String>{};
  int? _saved;
  int? _total;

  @override
  void didUpdateWidget(_DayPhotos oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_sameGallery(oldWidget.gallery, widget.gallery)) return;
    _selecting = false;
    _saving = false;
    _cancel = true;
    _picked.clear();
    _saved = null;
    _total = null;
  }

  bool _sameGallery(List<MediaRef> a, List<MediaRef> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  void _onTile(MediaRef media) {
    if (_saving) return;
    if (_selecting) {
      setState(() {
        final id = media.id.value;
        if (!_picked.add(id)) _picked.remove(id);
      });
      return;
    }
    MediaPreview.open(context, media, gallery: widget.gallery);
  }

  void _selectAll() {
    setState(() {
      _picked
        ..clear()
        ..addAll(widget.gallery.map((media) => media.id.value));
    });
  }

  void _leaveSelect() {
    setState(() {
      _selecting = false;
      _picked.clear();
      _saved = null;
      _total = null;
    });
  }

  Future<void> _save() async {
    final items = widget.gallery
        .where((media) => _picked.contains(media.id.value))
        .toList();
    if (items.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _cancel = false;
      _saved = 0;
      _total = items.length;
    });
    final result = await ref.read(saveMediaToGalleryProvider).saveAll(
          items,
          isCancelled: () => _cancel,
          onSaved: (saved, total) {
            if (!mounted) return;
            setState(() {
              _saved = saved;
              _total = total;
            });
          },
        );
    if (!mounted) return;
    final message = result.fold(
      (failure) => failure.message,
      (saved) => 'Saved $saved of ${items.length}',
    );
    setState(() {
      _saving = false;
      _selecting = false;
      _picked.clear();
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selecting ? _picked : const <String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!_selecting)
                TextButton(
                  key: const Key('calendar-select-media'),
                  onPressed: () => setState(() {
                    _selecting = true;
                    _saved = null;
                    _total = null;
                  }),
                  child: const Text('Select'),
                )
              else ...[
                TextButton(
                  onPressed: _saving ? null : _selectAll,
                  child: const Text('Select all'),
                ),
                TextButton(
                  key: const Key('calendar-save-selected'),
                  onPressed: _saving || _picked.isEmpty
                      ? null
                      : () => unawaited(_save()),
                  child: const Text('Save'),
                ),
                TextButton(
                  onPressed: () {
                    _cancel = true;
                    if (!_saving) _leaveSelect();
                  },
                  child: const Text('Cancel'),
                ),
              ],
            ],
          ),
        ),
        if (_saved != null && _total != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('Saved $_saved of $_total'),
          ),
        if (widget.storyTiles.isNotEmpty)
          SharedTodaySection(
            key: SharedTodaySection.sectionKey,
            title: 'SHARED TODAY',
            tiles: widget.storyTiles,
            keptUntil: widget.keptUntil,
            selectedIds: selected,
            onTileTap: _onTile,
          ),
        for (var i = 0; i < widget.shares.length; i++)
          _share(
            widget.shares[i],
            widget.storyTiles.isNotEmpty || i > 0 ? 20.0 : 24.0,
            selected,
          ),
      ],
    );
  }

  Widget _share(DayShare share, double topPadding, Set<String> selected) {
    final nickname =
        ref.watch(memberPresentationProvider(share.author.value)).nickname;
    return SharedTodaySection(
      title: 'SHARED BY ${nickname.toUpperCase()}',
      tiles: share.media,
      keptUntil: null,
      topPadding: topPadding,
      selectedIds: selected,
      onTileTap: _onTile,
    );
  }
}
