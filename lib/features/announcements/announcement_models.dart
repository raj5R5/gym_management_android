import '../admin_dashboard/models/dashboard_models.dart';

enum AnnouncementAudience {
  everyone('everyone', 'Everyone'),
  members('members', 'Members'),
  activeMembers('active_members', 'Active members'),
  trainers('trainers', 'Trainers');

  const AnnouncementAudience(this.wire, this.label);
  final String wire, label;
}

enum AnnouncementStatus { scheduled, sending, sent, cancelled }

class Announcement {
  Announcement.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      title = json['title'] as String,
      body = json['body'] as String,
      audience = AnnouncementAudience.values.firstWhere(
        (a) => a.wire == json['audience'],
      ),
      status = AnnouncementStatus.values.byName(json['status'] as String),
      sendAt = DateTime.parse(json['sendAt'] as String).toLocal(),
      sentAt = json['sentAt'] == null
          ? null
          : DateTime.parse(json['sentAt'] as String).toLocal(),
      recipientCount = json['recipientCount'] as int?,
      createdAt = DateTime.parse(json['createdAt'] as String).toLocal();

  final String id, title, body;
  final AnnouncementAudience audience;
  final AnnouncementStatus status;
  final DateTime sendAt, createdAt;
  final DateTime? sentAt;
  final int? recipientCount;
}

class MemberAnnouncement {
  MemberAnnouncement.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      title = json['title'] as String,
      body = json['body'] as String,
      sentAt = DateTime.parse(json['sentAt'] as String).toLocal();

  final String id, title, body;
  final DateTime sentAt;
}

/// Inclusive gym-local calendar dates, represented at UTC midnight for arithmetic.
class HolidayPeriod {
  HolidayPeriod.fromJson(Map<String, dynamic> json)
    : title = json['title'] as String,
      startDate = CalendarDate.parse(json['startDate'] as String).value,
      endDate = CalendarDate.parse(json['endDate'] as String).value {
    final days = endDate.difference(startDate).inDays + 1;
    if (days < 1 || days > 31) {
      throw const FormatException('Invalid holiday dates.');
    }
  }

  final String title;
  final DateTime startDate, endDate;

  bool isNear(DateTime today) {
    final day = CalendarDate.fromPicker(today).value;
    return !endDate.isBefore(day) &&
        !startDate.isAfter(day.add(const Duration(days: 7)));
  }

  Iterable<DateTime> get closedDays sync* {
    for (
      var day = startDate;
      !day.isAfter(endDate);
      day = day.add(const Duration(days: 1))
    ) {
      yield day;
    }
  }
}

class Holiday extends HolidayPeriod {
  Holiday.fromJson(super.json)
    : id = json['id'] as String,
      days = json['days'] as int,
      extendPlans = json['extendPlans'] as bool,
      extendedCount = json['extendedCount'] as int,
      status = json['status'] as String,
      createdAt = DateTime.parse(json['createdAt'] as String).toLocal(),
      super.fromJson();

  final String id, status;
  final bool extendPlans;
  final int days, extendedCount;
  final DateTime createdAt;

  bool canCancel(DateTime today) =>
      status == 'active' &&
      extendedCount == 0 &&
      startDate.isAfter(CalendarDate.fromPicker(today).value);
}
