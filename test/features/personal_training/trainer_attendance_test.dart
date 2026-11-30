import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/app.dart';
import 'package:gym_management_app/app/router/app_router.dart';
import 'package:gym_management_app/app/router/app_routes.dart';
import 'package:gym_management_app/core/push/push_platform.dart';
import 'package:gym_management_app/core/push/push_registrar.dart';
import 'package:gym_management_app/features/auth/models/auth_models.dart';
import 'package:gym_management_app/features/auth/models/session_state.dart';
import 'package:gym_management_app/features/auth/providers/auth_providers.dart';
import 'package:gym_management_app/features/auth/providers/session_controller.dart';
import 'package:gym_management_app/features/personal_training/pt.dart';
import 'package:gym_management_app/features/personal_training/trainer_clients.dart';
import 'package:gym_management_app/features/visits/qr_scan_page.dart';

import '../auth/auth_fakes.dart';
import 'pt_fakes.dart';

AuthGymAccess grant(String gym, AuthRole role, {bool active = true}) =>
    AuthGymAccess(
      id: '$role-$gym',
      gymId: gym,
      role: role,
      status: active ? AccountStatus.active : AccountStatus.inactive,
    );

SessionAuthenticated session(List<AuthGymAccess> grants) =>
    SessionAuthenticated(
      AuthIdentity(user: syntheticIdentity().user, gymAccess: grants),
    );

class _Restoring extends SessionController {
  @override
  SessionState build() => const SessionLoading(SessionOperation.restoring);
  void finish(List<AuthGymAccess> grants) => state = session(grants);
}

class _Tap implements PushPlatform {
  late final void Function(String route) open;
  @override
  Future<void> start({required void Function(String route) onOpen}) async =>
      open = onOpen;
  void announcement(String gym) =>
      open(pushRoute({'type': 'announcement', 'gymId': gym})!);
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
}

Map<String, dynamic> entry(int i) => {
  'id': 'a$i',
  'title': 'Update $i',
  'body': 'News $i',
  'sentAt': '2026-11-29T01:30:00Z',
};

void main() {
  testWidgets(
    'trainer scans the gym QR, sees refreshed attendance and opens the full feed',
    (tester) async {
      var checkedIn = false;
      final now = DateTime.now().toUtc();
      final next = now.add(const Duration(hours: 6)).toIso8601String();
      const code = 'AbCdEfGhIjKlMnOpQrStUvWxYz012345';
      final adapter = CallbackAdapter((r) {
        if (r.path == 'me/check-in') {
          expect(r.method, 'POST');
          expect(r.data, {'code': code});
          checkedIn = true;
          return jsonResponse(
            success({
              'role': 'trainer',
              'gymName': 'Iron Den',
              'visit': {'checkedInAt': now.toIso8601String()},
              'nextCheckInAt': next,
            }),
          );
        }
        expect(r.method, 'GET');
        if (r.path == 'me/gyms/$gymId/trainer-announcements') {
          return jsonResponse(
            success({
              'items': [for (var i = 1; i <= 4; i++) entry(i)],
            }),
          );
        }
        expect(r.path, 'me/gyms/$gymId/trainer-home');
        return jsonResponse(
          success({
            'today': '2026-11-30',
            'gym': {'name': 'Iron Den'},
            'visits': {
              'calendarDays': ['2026-11-28', if (checkedIn) '2026-11-30'],
              'thisMonth': checkedIn ? 2 : 1,
              'lastCheckInAt': checkedIn ? now.toIso8601String() : null,
              'nextCheckInAt': checkedIn ? next : null,
            },
            'holidays': [
              {
                'title': 'Repairs',
                'startDate': '2026-11-29',
                'endDate': '2026-11-29',
              },
              {
                'title': 'Cleaning',
                'startDate': '2026-12-01',
                'endDate': '2026-12-01',
              },
            ],
            'announcements': [for (var i = 1; i <= 3; i++) entry(i)],
          }),
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authenticatedApiClientProvider.overrideWithValue(
              Dio()..httpClientAdapter = adapter,
            ),
            sessionControllerProvider.overrideWithBuild(
              (ref, _) => session([grant(gymId, AuthRole.trainer)]),
            ),
            ptRepositoryProvider.overrideWithValue(FakePtRepository()),
            myClientsProvider.overrideWith((_) async => []),
          ],
          child: const GymApp(animateDecorations: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gym closed 1 Dec · Cleaning'), findsOneWidget);
      expect(find.byKey(const ValueKey('closed-2026-11-29')), findsOneWidget);
      expect(find.byKey(const ValueKey('visited-2026-11-28')), findsOneWidget);
      expect(find.text('1 this month'), findsOneWidget);
      await tester.tap(find.text('Scan gym QR'));
      await tester.pumpAndSettle();
      Navigator.pop(
        tester.element(find.byType(QrScanPage)),
        'muscledesk://gym/$code',
      );
      await tester.pumpAndSettle();
      expect(find.text('In today'), findsOneWidget);
      expect(
        find.textContaining('You can check in again after'),
        findsOneWidget,
      );
      expect(find.text('2 this month'), findsOneWidget);
      expect(find.byKey(const ValueKey('visited-2026-11-30')), findsOneWidget);
      await tester.scrollUntilVisible(find.text('See all'), 220);
      expect(find.text('Update 3'), findsOneWidget);
      expect(find.text('Update 4'), findsNothing);
      expect(
        adapter.requests.where((r) => r.path.endsWith('announcements')),
        isEmpty,
      );
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      expect(find.text('Update 4'), findsOneWidget);
      expect(
        adapter.requests.last.path,
        'me/gyms/$gymId/trainer-announcements',
      );
    },
  );

  testWidgets(
    'announcement taps resolve the sending gym role after restore and while signed in',
    (tester) async {
      final tap = _Tap();
      final adapter = CallbackAdapter(
        (r) => jsonResponse(
          success({
            'items': [entry(1)],
          }),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(_Restoring.new),
          pushPlatformProvider.overrideWithValue(tap),
          authenticatedApiClientProvider.overrideWithValue(
            Dio()..httpClientAdapter = adapter,
          ),
          ptRepositoryProvider.overrideWithValue(FakePtRepository()),
          myClientsProvider.overrideWith((_) async => []),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const GymApp(animateDecorations: false),
        ),
      );
      tap.announcement('second');
      expect(adapter.requests, isEmpty);
      (container.read(sessionControllerProvider.notifier) as _Restoring)
          .finish([
            grant('first', AuthRole.member),
            grant('second', AuthRole.member),
            grant('second', AuthRole.trainer),
          ]);
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        AppRoutes.trainerAnnouncementsFor('second'),
      );
      expect(
        adapter.requests.last.path,
        'me/gyms/second/trainer-announcements',
      );
      tap.announcement('first');
      await tester.pumpAndSettle();
      expect(
        container.read(appRouterProvider).state.uri.path,
        AppRoutes.memberAnnouncementsFor('first'),
      );
      expect(adapter.requests.last.path, 'me/gyms/first/announcements');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('trainer feed requires active trainer access at that gym', () {
    final route = AppRoutes.trainerAnnouncementsFor('second');
    expect(
      appRedirect(session([grant('second', AuthRole.trainer)]), route),
      isNull,
    );
    for (final access in [
      grant('second', AuthRole.trainer, active: false),
      grant('first', AuthRole.trainer),
      grant('second', AuthRole.member),
    ]) {
      expect(appRedirect(session([access]), route), AppRoutes.home);
    }
  });
}
