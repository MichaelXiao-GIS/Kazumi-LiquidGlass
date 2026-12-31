import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kazumi/bean/widget/state_presentation.dart';
import 'package:kazumi/modules/my/watch_stats.dart';
import 'package:kazumi/pages/my/my_space_view.dart';
import 'package:kazumi/pages/my/weekly_watch_chart.dart';

const _gap = 8.0;
const _padding = EdgeInsets.fromLTRB(16, 0, 16, 16);
const _sectionGap = 24.0;

class MyCompactView extends StatelessWidget {
  const MyCompactView({
    super.key,
    required this.stats,
    required this.ruleCount,
    required this.onOpen,
  });

  final WatchStats stats;
  final int ruleCount;
  final ValueChanged<MyDestination> onOpen;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final minTilesHeight = math.max(80.0, 64 * textScale) * 3 + _gap * 2;
    final colors = Theme.of(context).colorScheme;
    final rows = [
      [
        _Tile(
          title: '历史记录',
          caption: '${stats.watchedBangumiCount} 部番剧 · '
              '${stats.watchedEpisodeCount} 集',
          icon: Icons.history_rounded,
          color: colors.primary,
          foreground: colors.onPrimary,
          onTap: () => onOpen(MyDestination.history),
        ),
      ],
      [
        _Tile(
          title: '下载',
          caption: '${stats.downloadTaskCount} 集',
          icon: Icons.download_rounded,
          color: colors.secondaryContainer,
          foreground: colors.onSecondaryContainer,
          onTap: () => onOpen(MyDestination.downloads),
        ),
        _Tile(
          title: '规则',
          caption: '$ruleCount 条',
          icon: Icons.extension_rounded,
          color: colors.secondaryContainer,
          foreground: colors.onSecondaryContainer,
          onTap: () => onOpen(MyDestination.rules),
        ),
      ],
      [
        _Tile(
          title: '外观',
          icon: Icons.palette_rounded,
          color: colors.surfaceContainerHigh,
          foreground: colors.onSurface,
          onTap: () => onOpen(MyDestination.theme),
        ),
        _Tile(
          title: '同步',
          icon: Icons.cloud_sync_rounded,
          color: colors.surfaceContainerHigh,
          foreground: colors.onSurface,
          onTap: () => onOpen(MyDestination.sync),
        ),
      ],
    ];
    final tiles = Column(
      spacing: _gap,
      children: [
        for (final row in rows)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [for (final tile in row) Expanded(child: tile)],
            ),
          ),
      ],
    );
    return LayoutBuilder(builder: (context, constraints) {
      final padding = _padding.copyWith(
        bottom: _padding.bottom + MediaQuery.paddingOf(context).bottom,
      );
      final viewport = constraints.maxHeight - padding.vertical;
      final barWidth = math.min(
        WeeklyWatchChart.maxBarWidth,
        (constraints.maxWidth - padding.horizontal - WeeklyWatchChart.gap * 6) / 7,
      );
      // The total, the bars at a 1:4 ratio and the day labels.
      final chartHeight = 88 + 12 + barWidth * 4 + 8 + 20 * textScale;
      final tilesHeight = (viewport - chartHeight - _sectionGap)
          .clamp(minTilesHeight, minTilesHeight + 48);
      return SingleChildScrollView(
        key: const PageStorageKey('my-compact'),
        padding: padding,
        child: Column(
          spacing: _sectionGap,
          children: [
            SizedBox(height: chartHeight, child: WeeklyWatchChart(week: stats.week)),
            SizedBox(height: tilesHeight, child: tiles),
          ],
        ),
      );
    });
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.icon,
    required this.color,
    required this.foreground,
    required this.onTap,
    this.caption,
  });

  final String title;
  final String? caption;
  final IconData icon;
  final Color color;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SpringButtonShape(
      style: StateActionButton.styleOf(context).copyWith(
        backgroundColor: WidgetStatePropertyAll(color),
        foregroundColor: WidgetStatePropertyAll(foreground),
        padding:
            const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 24)),
        shape: WidgetStateProperty.resolveWith((states) => states
                .contains(WidgetState.pressed)
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
            : const StadiumBorder()),
      ),
      builder: (style, states) => FilledButton.tonal(
        style: style,
        statesController: states,
        onPressed: onTap,
        child: Row(
          spacing: 16,
          children: [
            Icon(icon, size: 28),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                        color: foreground, fontWeight: FontWeight.w700),
                  ),
                  if (caption != null)
                    Text(
                      caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(color: foreground),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
