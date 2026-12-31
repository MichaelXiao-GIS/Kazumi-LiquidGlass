import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kazumi/modules/my/watch_stats.dart';

class WeeklyWatchChart extends StatelessWidget {
  const WeeklyWatchChart({
    super.key,
    required this.week,
    this.inlineTitle = false,
  });

  static const maxBarWidth = 64.0;
  static const gap = 8.0;
  final bool inlineTitle;

  final List<WatchedDay> week;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final total = week.fold(0, (sum, day) => sum + day.episodes);
    final most = week.fold(1, (most, day) => math.max(most, day.episodes));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 8,
          children: [
            if (inlineTitle)
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('近 7 天观看', style: text.titleMedium),
                ),
              ),
            Flexible(
              flex: inlineTitle ? 0 : 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$total',
                  textScaler: TextScaler.noScaling,
                  style: text.displayLarge?.copyWith(
                    color: colors.onSurface,
                    fontSize: inlineTitle ? 32 : 88,
                    height: 1,
                    letterSpacing: inlineTitle ? 0 : -3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Text(
              '集',
              style: text.titleLarge?.copyWith(color: colors.onSurface),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              for (final day in week)
                Expanded(
                  child: _buildDay(context, day, most, day == week.last),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDay(BuildContext context, WatchedDay day, int most, bool today) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final label = today ? '今天' : '周${'一二三四五六日'[day.date.weekday - 1]}';
    return Semantics(
      label: '$label ${day.episodes} 集',
      excludeSemantics: true,
      child: Column(
        spacing: 8,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = math.min(constraints.maxWidth, maxBarWidth);
                final height = constraints.maxHeight * day.episodes / most;
                return Container(
                  width: width,
                  alignment: Alignment.bottomCenter,
                  decoration: ShapeDecoration(
                    color: colors.surfaceContainerHigh,
                    shape: const StadiumBorder(),
                  ),
                  child: day.episodes == 0
                      ? null
                      : Container(
                          height: math.max(width, height),
                          alignment: Alignment.topCenter,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: ShapeDecoration(
                            color: today
                                ? colors.tertiary
                                : colors.tertiaryContainer,
                            shape: const StadiumBorder(),
                          ),
                          child: SizedBox(
                            height: width,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${day.episodes}',
                                style: text.titleMedium?.copyWith(
                                  color: today
                                      ? colors.onTertiary
                                      : colors.onTertiaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: text.labelLarge?.copyWith(
                color: today ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: today ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
