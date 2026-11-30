import 'package:flutter/material.dart';

import '../../app/theme/design_tokens.dart';

/// Twenty weeks of gym visits, one square per day, like a contribution graph.
/// Columns are weeks (Monday at the top), oldest on the left.
class AttendanceCalendar extends StatelessWidget {
  const AttendanceCalendar({
    super.key,
    required this.today,
    required this.visited,
    this.weeks = 20,
    this.closed = const {},
  });

  /// The gym-local today as a UTC-midnight day.
  final DateTime today;

  /// Visited days as UTC-midnight days.
  final Set<DateTime> visited, closed;
  final int weeks;

  /// Dates compared as plain calendar days (UTC midnight), however they were parsed.
  static DateTime _day(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  DateTime get _today => _day(today);

  DateTime get _start {
    final monday = _today.subtract(Duration(days: _today.weekday - 1));
    return monday.subtract(Duration(days: 7 * (weeks - 1)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = _today, start = _start;
    final days = {for (final day in visited) _day(day)};
    final closedDays = {for (final day in closed) _day(day)};
    final count = days
        .where((day) => !day.isBefore(start) && !day.isAfter(today))
        .length;
    return Semantics(
      label:
          '$count ${count == 1 ? 'day' : 'days'} at the gym in the last $weeks weeks',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 3.0;
              final cell = ((constraints.maxWidth - gap * (weeks - 1)) / weeks)
                  .clamp(6.0, 18.0);
              return SizedBox(
                height: cell * 7 + gap * 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var week = 0; week < weeks; week++)
                      Column(
                        children: [
                          for (var weekday = 0; weekday < 7; weekday++)
                            _Day(
                              day: start.add(
                                Duration(days: week * 7 + weekday),
                              ),
                              today: today,
                              visited: days,
                              closed: closedDays,
                              size: cell,
                              gap: weekday == 6 ? 0 : gap,
                              filled: AppPalette.accentLight,
                              empty: scheme.onSurface.withValues(alpha: .08),
                            ),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
          if (closedDays.any(
            (day) =>
                !day.isBefore(start) &&
                day.isBefore(start.add(Duration(days: weeks * 7))),
          ))
            Row(
              children: [
                Icon(Icons.remove, size: 14, color: scheme.outline),
                const SizedBox(width: AppSpacing.xs),
                Text('Gym closed', style: theme.textTheme.bodySmall),
              ],
            ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$count ${count == 1 ? 'day' : 'days'} at the gym in the last $weeks weeks',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.today,
    required this.visited,
    required this.closed,
    required this.size,
    required this.gap,
    required this.filled,
    required this.empty,
  });
  final DateTime day, today;
  final Set<DateTime> visited, closed;
  final double size, gap;
  final Color filled, empty;

  @override
  Widget build(BuildContext context) {
    final future = day.isAfter(today);
    final went = visited.contains(day);
    final isClosed = closed.contains(day);
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      key: isClosed
          ? ValueKey('closed-${day.toIso8601String().substring(0, 10)}')
          : null,
      child: Container(
        key: went
            ? ValueKey('visited-${day.toIso8601String().substring(0, 10)}')
            : null,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isClosed && !went
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : future
              ? Colors.transparent
              : went
              ? filled
              : empty,
          borderRadius: BorderRadius.circular(size / 4),
          border: day == today
              ? Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 1,
                )
              : null,
        ),
        child: isClosed
            ? Icon(
                Icons.remove,
                semanticLabel:
                    'Gym closed ${MaterialLocalizations.of(context).formatMediumDate(day)}',
                size: size,
                color: Theme.of(context).colorScheme.outline,
              )
            : null,
      ),
    );
  }
}
