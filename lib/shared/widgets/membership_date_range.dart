import 'package:flutter/material.dart';

/// Displays saved calendar components without shifting timezone. The backend's
/// end date is exclusive (the first day after the plan); people read the last
/// day they can train, so that is what is shown. Month names match the app's
/// current English UI.
class MembershipDateRange extends StatelessWidget {
  const MembershipDateRange({
    super.key,
    required this.start,
    required this.end,
    this.previous = false,
    this.singleLine = false,
  });
  final DateTime start, end;
  final bool previous;
  final bool singleLine;
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static String _date(DateTime value) =>
      '${value.day} ${_months[value.month - 1]} ${value.year}';

  /// The last day of the plan: the day before the exclusive end date.
  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);
  String get label => '${_date(start)} – ${_date(lastDay)}';
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: singleLine ? 10 : 12);
    return Semantics(
      label:
          '${previous ? 'Previous membership' : 'Membership'} dates: $label.',
      child: ExcludeSemantics(
        child: singleLine
            ? FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(label, style: style, maxLines: 1, softWrap: false),
              )
            : Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  Text('${_date(start)} –', style: style, softWrap: true),
                  Text(_date(lastDay), style: style, softWrap: true),
                ],
              ),
      ),
    );
  }
}
