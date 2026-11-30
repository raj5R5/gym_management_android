import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/theme/app_theme.dart';
import 'package:gym_management_app/features/admin_dashboard/providers/dashboard_providers.dart';
import 'package:gym_management_app/features/member_app/attendance_calendar.dart';
import 'package:gym_management_app/features/visits/gym_qr.dart';
import 'package:gym_management_app/features/visits/gym_qr_page.dart';

import '../auth/auth_fakes.dart';

const code = 'AbCdEfGhIjKlMnOpQrStUvWxYz012345';

class _Qr extends GymQrRepository {
  _Qr() : super(Dio());
  final calls = <String>[];

  /// When set, the reset waits for this before answering.
  Completer<void>? holdReset;
  var current = 'muscledesk://gym/$code';
  @override
  Future<GymQr> gymQr(String gymId) async {
    calls.add('get:$gymId');
    if (gymId == 'g2') {
      return GymQr(qr: 'muscledesk://gym/${'B' * 32}', gymName: 'Second gym');
    }
    return GymQr(qr: current, gymName: 'Iron Den', joinCode: '78FJJQ');
  }

  @override
  Future<GymQr> resetGymQr(String gymId) async {
    calls.add('reset:$gymId');
    await holdReset?.future;
    current = 'muscledesk://gym/${'Z' * 32}';
    return GymQr(qr: current, gymName: 'Iron Den', joinCode: '78FJJQ');
  }
}

void main() {
  GymQrRepository repository(ResponseBody Function(RequestOptions) respond) =>
      GymQrRepository(Dio()..httpClientAdapter = CallbackAdapter(respond));

  test(
    'a check-in reply gives the gym, the time and the next allowed time',
    () async {
      final done = await repository(
        (_) => jsonResponse(
          success({
            'gymName': 'Iron Den',
            'visit': {'checkedInAt': '2026-11-30T04:30:00.000Z'},
            'nextCheckInAt': '2026-11-30T10:30:00.000Z',
          }),
          status: 201,
        ),
      ).checkIn(code);
      expect(done.gymName, 'Iron Den');
      expect(
        done.nextCheckInAt.difference(done.checkedInAt),
        const Duration(hours: 6),
      );
    },
  );

  test('too soon says when to come back; other refusals are plain', () async {
    Future<GymQrFailure> refusal(
      String errorCode, [
      Map<String, dynamic>? details,
    ]) async {
      try {
        await repository(
          (_) => jsonResponse({
            'success': false,
            'error': {'code': errorCode, 'details': ?details},
          }, status: 429),
        ).checkIn(code);
      } on GymQrFailure catch (failure) {
        return failure;
      }
      throw StateError('expected a refusal');
    }

    final soon = await refusal('CHECK_IN_TOO_SOON', {
      'lastCheckInAt': '2026-11-30T04:30:00.000Z',
      'nextCheckInAt': '2026-11-30T10:30:00.000Z',
    });
    expect(soon.message, 'You checked in recently.');
    expect(
      soon.nextCheckInAt,
      DateTime.parse('2026-11-30T10:30:00.000Z').toLocal(),
    );
    expect(
      (await refusal('NOT_A_MEMBER_HERE')).message,
      'You are not an active member of this gym.',
    );
    expect((await refusal('MEMBERSHIP_NOT_ACTIVE')).message, contains('Renew'));
    // A paused or not-yet-started plan is paid: do not tell them to renew.
    expect(
      (await refusal('MEMBERSHIP_NOT_ACTIVE', {
        'membershipState': 'frozen',
        'frozenUntil': '2026-12-15',
      })).message,
      'Your membership is frozen until 2026-12-15. Ask the front desk to unfreeze it.',
    );
    expect(
      (await refusal('MEMBERSHIP_NOT_ACTIVE', {
        'membershipState': 'upcoming',
      })).message,
      contains('hasn’t started yet'),
    );
    expect(
      (await refusal('GYM_QR_NOT_RECOGNISED')).message,
      contains('current QR'),
    );
  });

  testWidgets('the attendance calendar fills visited days and counts them', (
    tester,
  ) async {
    final today = DateTime.utc(2026, 11, 30); // a Monday
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: AttendanceCalendar(
              today: DateTime(2026, 11, 30), // parsed as local time in the app
              visited: {
                DateTime(2026, 11, 30),
                DateTime(2026, 11, 28),
                DateTime(2026, 6, 1), // older than 20 weeks: not shown
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('2 days at the gym in the last 20 weeks'), findsOneWidget);
    expect(
      find.byKey(
        ValueKey('visited-${today.toIso8601String().substring(0, 10)}'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('visited-2026-11-28')), findsOneWidget);
    expect(find.byKey(const ValueKey('visited-2026-06-01')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the owner sees the gym QR and can replace it after confirming', (
    tester,
  ) async {
    final qr = _Qr();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminGymIdsProvider.overrideWithValue(['g1', 'g2']),
          gymQrRepositoryProvider.overrideWithValue(qr),
          adminGymProvider.overrideWithBuild(
            (ref, _) => (userId: 'u1', gymId: 'g1'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(body: GymQrPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gym-qr')), findsOneWidget);
    expect(find.text('Iron Den'), findsOneWidget);
    expect(find.textContaining('gym code 78FJJQ'), findsOneWidget);
    // The page is a lazy list: scroll the button into existence first.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reset-gym-qr')),
      200,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-gym-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep current QR'));
    await tester.pumpAndSettle();
    expect(qr.calls, ['get:g1']);
    await tester.tap(find.byKey(const ValueKey('reset-gym-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make new QR'));
    await tester.pumpAndSettle();
    // The new QR shows straight from the reset, so Print never uses the old one.
    expect(qr.calls, ['get:g1', 'reset:g1']);
    expect(
      find.byKey(ValueKey('gym-qr:muscledesk://gym/${'Z' * 32}')),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('gym-qr:muscledesk://gym/$code')), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GymQrPage)),
    );
    container.read(adminGymProvider.notifier).selectGym('g2');
    await tester.pumpAndSettle();
    expect(find.text('Second gym'), findsOneWidget);
    expect(find.byKey(ValueKey('gym-qr:${qr.current}')), findsNothing);
  });

  testWidgets('leaving while a new QR is made still reports it as made', (
    tester,
  ) async {
    final qr = _Qr()..holdReset = Completer<void>();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gymQrRepositoryProvider.overrideWithValue(qr),
          adminGymProvider.overrideWithBuild(
            (ref, _) => (userId: 'u1', gymId: 'g1'),
          ),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.dark,
          home: const Scaffold(body: Text('Dashboard')),
        ),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: GymQrPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reset-gym-qr')),
      200,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-gym-qr')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make new QR'));
    await tester.pump();
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    qr.holdReset!.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('New QR ready. Print it to replace the old one.'),
      findsOneWidget,
    );
    expect(find.text('The QR could not be replaced. Try again.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('the poster is a one-page PDF', () async {
    final bytes = await gymQrPoster(
      const GymQr(
        qr: 'muscledesk://gym/$code',
        gymName: 'Iron Den',
        joinCode: '78FJJQ',
      ),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
