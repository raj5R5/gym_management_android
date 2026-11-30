import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_management_app/app/app.dart';
import 'package:gym_management_app/app/router/app_routes.dart';
import 'package:gym_management_app/core/push/push_platform.dart';
import 'package:gym_management_app/core/push/push_registrar.dart';
import 'package:gym_management_app/features/auth/models/session_state.dart';
import 'package:gym_management_app/features/auth/providers/auth_providers.dart';
import 'package:gym_management_app/features/auth/providers/session_controller.dart';
import 'package:gym_management_app/features/admin_dashboard/providers/dashboard_providers.dart';
import 'package:gym_management_app/features/announcements/announcements.dart';
import 'package:gym_management_app/features/announcements/announcements_page.dart';
import 'package:gym_management_app/features/announcements/holiday_notice.dart';
import 'package:gym_management_app/features/auth/models/auth_models.dart';
import 'package:gym_management_app/features/member_app/attendance_calendar.dart';
import 'package:gym_management_app/features/member_app/member_announcements_page.dart';
import 'package:gym_management_app/features/member_app/member_home.dart';
import 'package:gym_management_app/features/visits/visit_models.dart';
import 'package:gym_management_app/features/visits/visit_repository.dart';

import '../auth/auth_fakes.dart';
import 'announcements_test.dart' show announcement, holiday;

final gymDay = TodayVisits.fromJson({
  'date': '2026-12-18',
  'total': 0,
  'overrides': 0,
  'data': [],
  'pagination': {'page': 1, 'limit': 50, 'total': 0, 'totalPages': 0},
});

Future<void> ownerPage(
  WidgetTester tester,
  Widget child,
  CallbackAdapter adapter,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminGymProvider.overrideWithBuild(
          (ref, _) => (gymId: 'g1', userId: 'u1'),
        ),
        todayVisitsProvider(1).overrideWith((ref) async => gymDay),
        announcementsRepositoryProvider.overrideWithValue(
          AnnouncementsRepository(Dio()..httpClientAdapter = adapter),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _Restoring extends SessionController {
  @override
  SessionState build() => const SessionLoading(SessionOperation.restoring);

  void finish() => state = SessionAuthenticated(
    AuthIdentity(
      user: syntheticIdentity().user,
      gymAccess: [
        for (final gym in ['first', 'second'])
          AuthGymAccess(
            id: 'grant-$gym',
            gymId: gym,
            role: AuthRole.member,
            status: AccountStatus.active,
          ),
      ],
    ),
  );
}

class _LaunchPush implements PushPlatform {
  @override
  Future<void> start({required void Function(String route) onOpen}) async =>
      onOpen(
        pushRoute({
          'type': 'announcement',
          'gymId': 'second',
          'announcementId': 'a1',
        })!,
      );
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
}

void main() {
  testWidgets(
    'a cold-start announcement tap waits for restoration and opens the sending gym',
    (tester) async {
      final adapter = CallbackAdapter(
        (request) => jsonResponse(
          success({
            'items': [
              {
                'id': 'a1',
                'title': 'Second gym update',
                'body': 'We open early.',
                'sentAt': '2026-12-23T00:00:00Z',
              },
            ],
          }),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(_Restoring.new),
          authenticatedApiClientProvider.overrideWithValue(
            Dio()..httpClientAdapter = adapter,
          ),
          pushPlatformProvider.overrideWithValue(_LaunchPush()),
          memberHomeProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const GymApp(animateDecorations: false),
        ),
      );
      expect(adapter.requests, isEmpty);
      (container.read(sessionControllerProvider.notifier) as _Restoring)
          .finish();
      await tester.pumpAndSettle();
      expect(find.text('Second gym update'), findsOneWidget);
      expect(adapter.requests.single.path, 'me/gyms/second/announcements');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a scheduled announcement sends the chosen local date and time as a UTC instant',
    (tester) async {
      final adapter = CallbackAdapter(
        (r) => jsonResponse(
          success(r.method == 'GET' ? {'items': []} : announcement),
        ),
      );
      await ownerPage(tester, const AnnouncementsPage(), adapter);
      await tap(tester, 'New announcement');
      await tester.enterText(find.byType(TextFormField).first, 'Wednesday');
      await tester.enterText(find.byType(TextFormField).last, 'New hours');
      await tap(tester, 'Schedule');
      await tap(tester, 'Choose date');
      final date = DateTime.now().add(const Duration(days: 2));
      Navigator.pop(tester.element(find.byType(DatePickerDialog)), date);
      await tester.pumpAndSettle();
      await tap(tester, 'Choose time');
      Navigator.pop(
        tester.element(find.byType(TimePickerDialog)),
        const TimeOfDay(hour: 8, minute: 30),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Schedule announcement');
      expect(
        adapter.requests.singleWhere((r) => r.method == 'POST').data['sendAt'],
        DateTime(
          date.year,
          date.month,
          date.day,
          8,
          30,
        ).toUtc().toIso8601String(),
      );
    },
  );

  testWidgets(
    'owner composes, chooses audience, and only scheduled rows can be cancelled',
    (tester) async {
      var cancelled = false;
      final adapter = CallbackAdapter((r) {
        if (r.path.endsWith('/cancel')) cancelled = true;
        final scheduled = {
          ...announcement,
          'status': cancelled ? 'cancelled' : 'scheduled',
        };
        if (r.method == 'POST') return jsonResponse(success(scheduled));
        return jsonResponse(
          success({
            'items': [
              scheduled,
              {
                ...announcement,
                'id': 'a2',
                'title': 'Yesterday',
                'status': 'sent',
                'recipientCount': 0,
              },
            ],
          }),
        );
      });
      await ownerPage(tester, const AnnouncementsPage(), adapter);
      expect(find.textContaining('Sent to 0 recipients'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tap(tester, 'Cancel');
      await tap(tester, 'Keep announcement');
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      await tap(tester, 'Cancel');
      await tap(tester, 'Cancel announcement');
      expect(find.textContaining('Cancelled'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);

      await tap(tester, 'New announcement');
      await tap(tester, 'Send announcement');
      expect(find.text('Enter a title.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, ' Reminder ');
      await tester.enterText(find.byType(TextFormField).last, ' Bring water. ');
      await tap(tester, 'Trainers');
      await tap(tester, 'Schedule');
      await tap(tester, 'Schedule announcement');
      expect(find.text('Choose a date and time.'), findsOneWidget);
      await tap(tester, 'Send now');
      await tap(tester, 'Send announcement');
      expect(adapter.requests.where((r) => r.method == 'POST').last.data, {
        'title': 'Reminder',
        'body': 'Bring water.',
        'audience': 'trainers',
      });
    },
  );

  testWidgets(
    'holiday form defaults, inclusive extension confirmation and list refresh',
    (tester) async {
      var saved = false;
      final adapter = CallbackAdapter((r) {
        if (r.method == 'POST') saved = true;
        return jsonResponse(
          success(
            r.method == 'POST'
                ? holiday
                : {
                    'items': [
                      if (saved)
                        {...holiday, 'extendPlans': true, 'extendedCount': 3},
                    ],
                  },
          ),
        );
      });
      await ownerPage(tester, const HolidaysPage(), adapter);
      expect(find.text('No holidays yet.'), findsOneWidget);
      await tap(tester, 'Add holiday');
      expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .map((w) => w.value),
        [false, true],
      );
      await tester.enterText(find.byType(TextFormField), 'Christmas');
      await tap(tester, 'Choose closed dates');
      final picker = find.byType(DateRangePickerDialog);
      expect(
        tester.widget<DateRangePickerDialog>(picker).firstDate,
        DateTime(2026, 12, 18),
      );
      Navigator.pop(
        tester.element(picker),
        DateTimeRange(
          start: DateTime(2026, 12, 25),
          end: DateTime(2026, 12, 27),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, "Add these days to members' plans");
      await tap(tester, 'Save holiday');
      expect(
        find.text("Active plans will end 3 days later. This can't be undone."),
        findsOneWidget,
      );
      await tap(tester, 'Keep editing');
      expect(saved, isFalse);
      await tap(tester, 'Save holiday');
      await tap(tester, 'Extend plans');
      expect(adapter.requests.singleWhere((r) => r.method == 'POST').data, {
        'title': 'Christmas',
        'startDate': '2026-12-25',
        'endDate': '2026-12-27',
        'extendPlans': true,
        'announce': true,
      });
      expect(find.text('3 plans extended'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
    },
  );

  testWidgets(
    'the owner sees closures in the coming week and manual visits still count on closed days',
    (tester) async {
      await ownerPage(
        tester,
        Column(
          children: [
            const OwnerHolidayNotice(),
            AttendanceCalendar(
              today: DateTime(2026, 12, 25),
              weeks: 2,
              visited: {DateTime(2026, 12, 25)},
              closed: {DateTime.utc(2026, 12, 25)},
            ),
          ],
        ),
        CallbackAdapter(
          (_) => jsonResponse(
            success({
              'items': [
                holiday,
                {
                  ...holiday,
                  'title': 'Next year',
                  'startDate': '2027-01-01',
                  'endDate': '2027-01-01',
                },
              ],
            }),
          ),
        ),
      );
      expect(find.text('Gym closed 25–27 Dec · Christmas'), findsOneWidget);
      expect(find.textContaining('Next year'), findsNothing);
      expect(find.byKey(const ValueKey('closed-2026-12-25')), findsOneWidget);
      expect(find.byKey(const ValueKey('visited-2026-12-25')), findsOneWidget);
      expect(find.text('Gym closed'), findsOneWidget);
      expect(find.text('1 day at the gym in the last 2 weeks'), findsOneWidget);
    },
  );

  testWidgets(
    'member home previews three announcements and See all opens the full text',
    (tester) async {
      final adapter = CallbackAdapter(
        (_) => jsonResponse(
          success({
            'items': [
              for (var i = 1; i <= 4; i++)
                {
                  'id': 'a$i',
                  'title': 'News $i',
                  'body': 'Message $i',
                  'sentAt': '2026-12-24T07:00:00Z',
                },
            ],
          }),
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: MemberAnnouncementsCard()),
          ),
          GoRoute(
            path: AppRoutes.memberAnnouncementsFor('g1'),
            builder: (_, _) => const MemberAnnouncementsPage(gymId: 'g1'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memberGymIdProvider.overrideWithValue('g1'),
            memberGymsProvider.overrideWithValue(const [
              AuthGymAccess(
                id: 'grant',
                gymId: 'g1',
                role: AuthRole.member,
                status: AccountStatus.active,
              ),
            ]),
            announcementsRepositoryProvider.overrideWithValue(
              AnnouncementsRepository(Dio()..httpClientAdapter = adapter),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('News 3'), findsOneWidget);
      expect(find.text('News 4'), findsNothing);
      expect(tester.widget<Text>(find.text('Message 1')).maxLines, 3);
      await tap(tester, 'See all');
      expect(find.text('News 4'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Message 1')).maxLines, isNull);
      expect(adapter.requests.single.path, 'me/gyms/g1/announcements');
    },
  );
}
