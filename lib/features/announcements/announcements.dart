import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin_dashboard/models/dashboard_models.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import '../auth/data/auth_failure.dart';
import '../auth/providers/auth_providers.dart';
import 'announcement_models.dart';

class AnnouncementFailure implements Exception {
  const AnnouncementFailure(this.message);
  final String message;
}

class AnnouncementsRepository {
  AnnouncementsRepository(this._client);
  final Dio _client;

  Future<T> _call<T>(
    Future<Response<dynamic>> Function() call,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final envelope = (await call()).data;
      if (envelope is! Map || envelope['success'] != true) {
        throw const AnnouncementFailure('Unexpected response.');
      }
      return parse(envelope['data'] as Map<String, dynamic>);
    } on DioException catch (error) {
      final envelope = error.response?.data;
      final failure = envelope is Map ? envelope['error'] : null;
      throw AnnouncementFailure(switch (failure is Map
          ? failure['code']
          : null) {
        'ANNOUNCEMENT_NOT_SCHEDULED' =>
          'This announcement is no longer scheduled.',
        'HOLIDAY_OVERLAPS' => 'These dates overlap another holiday.',
        'HOLIDAY_PLANS_EXTENDED' =>
          'Plans have already been extended for this holiday.',
        'HOLIDAY_STARTED' => 'This holiday has already started.',
        'VALIDATION_ERROR' => 'Check the dates and details, then try again.',
        _ => AuthFailure.fromDio(error).message,
      });
    } on TypeError {
      throw const AnnouncementFailure('The server returned unexpected data.');
    } on FormatException {
      throw const AnnouncementFailure('The server returned unexpected data.');
    } on ArgumentError {
      throw const AnnouncementFailure('The server returned unexpected data.');
    } on StateError {
      throw const AnnouncementFailure('The server returned unexpected data.');
    }
  }

  Future<List<T>> _list<T>(
    String path,
    T Function(Map<String, dynamic>) parse,
  ) => _call(
    () => _client.get<dynamic>(path),
    (data) => [
      for (final item in data['items'] as List)
        parse(item as Map<String, dynamic>),
    ],
  );

  Future<List<Announcement>> announcements(String gymId) =>
      _list('gyms/$gymId/announcements', Announcement.fromJson);

  Future<List<MemberAnnouncement>> memberAnnouncements(String gymId) =>
      _list('me/gyms/$gymId/announcements', MemberAnnouncement.fromJson);

  Future<List<MemberAnnouncement>> trainerAnnouncements(String gymId) => _list(
    'me/gyms/$gymId/trainer-announcements',
    MemberAnnouncement.fromJson,
  );

  Future<Announcement> createAnnouncement(
    String gymId, {
    required String title,
    required String body,
    required AnnouncementAudience audience,
    DateTime? sendAt,
  }) => _call(
    () => _client.post<dynamic>(
      'gyms/$gymId/announcements',
      data: {
        'title': title.trim(),
        'body': body.trim(),
        'audience': audience.wire,
        if (sendAt != null) 'sendAt': sendAt.toUtc().toIso8601String(),
      },
    ),
    Announcement.fromJson,
  );

  Future<Announcement> cancelAnnouncement(String gymId, String id) => _call(
    () => _client.post<dynamic>(
      'gyms/$gymId/announcements/$id/cancel',
      data: <String, Object>{},
    ),
    Announcement.fromJson,
  );

  Future<List<Holiday>> holidays(String gymId) =>
      _list('gyms/$gymId/holidays', Holiday.fromJson);

  Future<Holiday> createHoliday(
    String gymId, {
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    required bool extendPlans,
    required bool announce,
  }) => _call(
    () => _client.post<dynamic>(
      'gyms/$gymId/holidays',
      data: {
        'title': title.trim(),
        'startDate': CalendarDate.fromPicker(startDate).toString(),
        'endDate': CalendarDate.fromPicker(endDate).toString(),
        'extendPlans': extendPlans,
        'announce': announce,
      },
    ),
    Holiday.fromJson,
  );

  Future<Holiday> cancelHoliday(String gymId, String id) => _call(
    () => _client.post<dynamic>(
      'gyms/$gymId/holidays/$id/cancel',
      data: <String, Object>{},
    ),
    Holiday.fromJson,
  );
}

final announcementsRepositoryProvider = Provider<AnnouncementsRepository>(
  (ref) => AnnouncementsRepository(ref.watch(authenticatedApiClientProvider)),
);

final ownerAnnouncementsProvider =
    FutureProvider.autoDispose<List<Announcement>>((ref) {
      final gym = ref.watch(adminGymProvider);
      if (gym == null) return const [];
      return ref
          .watch(announcementsRepositoryProvider)
          .announcements(gym.gymId);
    }, retry: (_, _) => null);

final ownerHolidaysProvider = FutureProvider.autoDispose<List<Holiday>>((ref) {
  final gym = ref.watch(adminGymProvider);
  if (gym == null) return const [];
  return ref.watch(announcementsRepositoryProvider).holidays(gym.gymId);
}, retry: (_, _) => null);

final memberAnnouncementsProvider = FutureProvider.autoDispose
    .family<List<MemberAnnouncement>, String>(
      (ref, gymId) =>
          ref.watch(announcementsRepositoryProvider).memberAnnouncements(gymId),
      retry: (_, _) => null,
    );

final trainerAnnouncementsProvider = FutureProvider.autoDispose
    .family<List<MemberAnnouncement>, String>(
      (ref, gymId) => ref
          .watch(announcementsRepositoryProvider)
          .trainerAnnouncements(gymId),
      retry: (_, _) => null,
    );
