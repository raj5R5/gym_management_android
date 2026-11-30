import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin_dashboard/models/dashboard_models.dart';
import '../visits/visit_repository.dart';
import 'announcement_models.dart';
import 'announcements.dart';

String holidayDates(HolidayPeriod holiday) {
  const months = [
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
  String date(DateTime day) => '${day.day} ${months[day.month - 1]}';
  final start = holiday.startDate, end = holiday.endDate;
  if (start == end) return date(start);
  if (start.year != end.year) {
    return '${date(start)} ${start.year}–${date(end)} ${end.year}';
  }
  if (start.month == end.month) return '${start.day}–${date(end)}';
  return '${date(start)}–${date(end)}';
}

class HolidayNotice extends StatelessWidget {
  const HolidayNotice({super.key, required this.holidays, required this.today});
  final Iterable<HolidayPeriod> holidays;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final holiday in holidays.where((h) => h.isNear(today)))
        Card(
          child: ListTile(
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(
              'Gym closed ${holidayDates(holiday)} · ${holiday.title}',
            ),
          ),
        ),
    ],
  );
}

class OwnerHolidayNotice extends ConsumerWidget {
  const OwnerHolidayNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final holidays = ref.watch(ownerHolidaysProvider).asData?.value;
    if (holidays == null || holidays.isEmpty) return const SizedBox.shrink();
    final visits = ref.watch(todayVisitsProvider(1)).asData?.value;
    if (visits == null) return const SizedBox.shrink();
    return HolidayNotice(
      holidays: holidays.where((h) => h.status == 'active'),
      today: CalendarDate.parse(visits.date).value,
    );
  }
}
