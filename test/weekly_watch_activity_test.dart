import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/modules/my/watch_stats.dart';
import 'package:kazumi/pages/my/my_compact_view.dart';
import 'package:kazumi/pages/my/my_space_view.dart';
import 'package:kazumi/utils/theme.dart';

void main() {
  test('activity uses the latest play per episode across rules and offline history', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime ago(int days) =>
        DateTime(today.year, today.month, today.day - days, 12);
    final show = BangumiItem.fromJson({
      'id': 1,
      'name': 'Example',
      'images': <String, String>{},
      'rating': {'score': 8.0},
    });
    final old = History(show, 2, 'legacy', ago(6), '', '')
      ..progresses = {1: Progress(1, 0, 1), 2: Progress(2, 0, 1)};
    final stream = History(show, 4, 'online', ago(2), '', '')
      ..progresses = {
        3: Progress(3, 0, 1, updatedAtMs: ago(7).millisecondsSinceEpoch),
        4: Progress(4, 0, 1, updatedAtMs: ago(2).millisecondsSinceEpoch),
      };
    final offline =
        History(
            show,
            4,
            'cache',
            now,
            '',
            '',
            entryKind: HistoryEntryKind.offline,
          )
          ..progresses = {
            4: Progress(4, 0, 1, updatedAtMs: now.millisecondsSinceEpoch),
          };
    final stats = WatchStats.from(
      histories: [offline, old, stream],
      downloadRecords: const [],
    );
    expect(stats.watchedBangumiCount, 1);
    expect(stats.watchedEpisodeCount, 4);
    expect(stats.week.last.date, today);
    expect(stats.week.map((day) => day.episodes), [1, 0, 0, 0, 0, 0, 1]);
  });

  for (final size in [
    const Size(376, 678),
    const Size(678, 466),
    const Size(1032, 1376),
    const Size(1376, 1032),
  ]) {
    testWidgets('iOS weekly chart and actions remain reachable at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final stats = WatchStats(
        watchedEpisodeCount: 1000,
        watchedBangumiCount: 123,
        week: List.generate(
          7,
          (i) => (date: DateTime(2026, 12, 25 + i), episodes: i),
        ),
      );
      MyDestination? destination;
      void onOpen(MyDestination value) => destination = value;
      final compact = size.width < 600;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosAppTheme(ThemeData()),
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: size,
                padding: const EdgeInsets.only(bottom: 80),
              ),
              child: compact
                  ? MyCompactView(stats: stats, ruleCount: 18, onOpen: onOpen)
                  : MySpaceView(stats: stats, onOpen: onOpen),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('今天'), findsOneWidget);
      expect(find.text('21'), findsOneWidget);
      if (!compact) {
        expect(find.text('近 7 天观看'), findsOneWidget);
        expect(find.text('观看统计'), findsOneWidget);
      }
      final scroll = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final action = find.text(compact ? '同步' : '关于 Kazumi');
      expect(
        tester.getRect(action).bottom,
        lessThanOrEqualTo(size.height - 80),
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(destination, compact ? MyDestination.sync : MyDestination.about);
      expect(tester.takeException(), isNull);
    });
  }
}
