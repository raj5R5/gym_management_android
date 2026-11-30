import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/router/app_router.dart';
import 'package:gym_management_app/app/router/app_routes.dart';
import 'package:gym_management_app/core/push/push_platform.dart';
import 'package:gym_management_app/features/announcements/announcement_models.dart';
import 'package:gym_management_app/features/announcements/announcements.dart';
import 'package:gym_management_app/features/auth/models/auth_models.dart';
import 'package:gym_management_app/features/auth/models/session_state.dart';
import 'package:gym_management_app/features/member_app/member_home.dart';
import 'package:gym_management_app/features/visits/gym_qr.dart';

import '../auth/auth_fakes.dart';
import '../member_app/member_app_test.dart' show homeJson;

const announcement = {
  'id': 'a1',
  'title': 'New hours',
  'body': 'We open at six.',
  'audience': 'active_members',
  'status': 'scheduled',
  'sendAt': '2026-12-25T04:30:00Z',
  'sentAt': null,
  'recipientCount': null,
  'createdAt': '2026-11-29T04:30:00Z',
};
const holiday = {
  'id': 'h1',
  'title': 'Christmas',
  'startDate': '2026-12-25',
  'endDate': '2026-12-27',
  'days': 3,
  'extendPlans': false,
  'extendedCount': 0,
  'status': 'active',
  'createdAt': '2026-11-29T04:30:00Z',
};
void main() {
  test(
    'owner and member endpoints use separate scopes and exact payloads',
    () async {
      final adapter = CallbackAdapter((request) {
        final isHoliday = request.path.contains('/holidays');
        final item = isHoliday ? holiday : announcement;
        if (request.method == 'POST') {
          return jsonResponse(
            success(item),
            status: request.path.endsWith('/cancel') ? 200 : 201,
          );
        }
        return jsonResponse(
          success({
            'items': [
              request.path.startsWith('me/')
                  ? {
                      'id': 'a2',
                      'title': 'Reminder',
                      'body': 'Bring water.',
                      'sentAt': '2026-12-24T05:30:00Z',
                    }
                  : item,
            ],
          }),
        );
      });
      final repo = AnnouncementsRepository(Dio()..httpClientAdapter = adapter);
      final scheduled = (await repo.announcements('g1')).single;
      expect(scheduled.status, AnnouncementStatus.scheduled);
      expect(scheduled.audience, AnnouncementAudience.activeMembers);
      expect(scheduled.sentAt, isNull);
      expect((await repo.memberAnnouncements('g2')).single.title, 'Reminder');
      final closed = (await repo.holidays('g1')).single;
      expect(
        closed.closedDays,
        List.generate(3, (i) => DateTime.utc(2026, 12, 25 + i)),
      );
      await repo.createAnnouncement(
        'g1',
        title: ' Hello ',
        body: ' Gym news ',
        audience: AnnouncementAudience.everyone,
      );
      final sendAt = DateTime.parse('2026-12-24T12:00:00+05:30');
      await repo.createAnnouncement(
        'g1',
        title: 'Later',
        body: 'Update',
        audience: AnnouncementAudience.activeMembers,
        sendAt: sendAt,
      );
      await repo.cancelAnnouncement('g1', 'a1');
      await repo.createHoliday(
        'g1',
        title: ' Christmas ',
        startDate: DateTime(2026, 12, 25),
        endDate: DateTime(2026, 12, 27),
        extendPlans: false,
        announce: true,
      );
      await repo.cancelHoliday('g1', 'h1');
      expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
        'GET gyms/g1/announcements',
        'GET me/gyms/g2/announcements',
        'GET gyms/g1/holidays',
        'POST gyms/g1/announcements',
        'POST gyms/g1/announcements',
        'POST gyms/g1/announcements/a1/cancel',
        'POST gyms/g1/holidays',
        'POST gyms/g1/holidays/h1/cancel',
      ]);
      expect(adapter.requests.skip(3).map((r) => r.data), [
        {'title': 'Hello', 'body': 'Gym news', 'audience': 'everyone'},
        {
          'title': 'Later',
          'body': 'Update',
          'audience': 'active_members',
          'sendAt': '2026-12-24T06:30:00.000Z',
        },
        <String, Object>{},
        {
          'title': 'Christmas',
          'startDate': '2026-12-25',
          'endDate': '2026-12-27',
          'extendPlans': false,
          'announce': true,
        },
        <String, Object>{},
      ]);
    },
  );

  test(
    'closed days are inclusive, and notice and cancellation use gym today',
    () {
      final home = MemberHome.fromJson({
        ...homeJson(),
        'holidays': [holiday],
      });
      expect(MemberHome.fromJson(homeJson()).holidays, isEmpty);
      expect(home.closedDays, {
        DateTime.utc(2026, 12, 25),
        DateTime.utc(2026, 12, 26),
        DateTime.utc(2026, 12, 27),
      });
      final h = Holiday.fromJson(holiday);
      for (final day in [18, 25, 26, 27]) {
        expect(h.isNear(DateTime(2026, 12, day)), isTrue);
      }
      for (final day in [17, 28]) {
        expect(h.isNear(DateTime(2026, 12, day)), isFalse);
      }
      expect(h.canCancel(DateTime(2026, 12, 24)), isTrue);
      expect(h.canCancel(DateTime(2026, 12, 25)), isFalse);
      expect(
        Holiday.fromJson({
          ...holiday,
          'extendPlans': true,
          'extendedCount': 1,
        }).canCancel(DateTime(2026, 12, 24)),
        isFalse,
      );
    },
  );

  test(
    'conflicts show the actionable reason and check-in gives the holiday title',
    () async {
      for (final entry in {
        'ANNOUNCEMENT_NOT_SCHEDULED': 'no longer scheduled',
        'HOLIDAY_PLANS_EXTENDED': 'already been extended',
        'HOLIDAY_STARTED': 'already started',
        'HOLIDAY_OVERLAPS': 'overlap',
      }.entries) {
        final repo = AnnouncementsRepository(
          Dio()
            ..httpClientAdapter = CallbackAdapter(
              (_) => jsonResponse(failureBody(entry.key), status: 409),
            ),
        );
        await expectLater(
          repo.cancelHoliday('g1', 'h1'),
          throwsA(
            isA<AnnouncementFailure>().having(
              (f) => f.message,
              'message',
              contains(entry.value),
            ),
          ),
        );
      }
      final qr = GymQrRepository(
        Dio()
          ..httpClientAdapter = CallbackAdapter(
            (_) => jsonResponse({
              'success': false,
              'error': {
                'code': 'GYM_CLOSED_TODAY',
                'details': {'title': 'Christmas', 'endDate': '2026-12-27'},
              },
            }, status: 409),
          ),
      );
      await expectLater(
        qr.checkIn('qr'),
        throwsA(
          isA<GymQrFailure>().having(
            (f) => f.message,
            'message',
            'The gym is closed today (Christmas).',
          ),
        ),
      );
    },
  );

  test('announcement taps open only the sending gym’s active member feed', () {
    SessionAuthenticated session(AuthRole role, String gymId) =>
        SessionAuthenticated(
          AuthIdentity(
            user: syntheticIdentity().user,
            gymAccess: [
              AuthGymAccess(
                id: 'grant',
                gymId: gymId,
                role: role,
                status: AccountStatus.active,
              ),
            ],
          ),
        );
    final route = pushRoute({
      'type': 'announcement',
      'gymId': 'g2',
      'announcementId': 'a1',
    })!;
    expect(route, AppRoutes.memberAnnouncementsFor('g2'));
    expect(appRedirect(session(AuthRole.member, 'g2'), route), isNull);
    expect(appRedirect(session(AuthRole.member, 'g1'), route), AppRoutes.home);
    expect(appRedirect(session(AuthRole.trainer, 'g2'), route), AppRoutes.home);
    expect(
      appRedirect(session(AuthRole.member, 'g2'), AppRoutes.announcements),
      AppRoutes.home,
    );
    expect(pushRoute({'type': 'announcement', 'gymId': '../other'}), isNull);
    expect(pushRoute({'route': '/home/notifications'}), '/home/notifications');
  });
}
