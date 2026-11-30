import 'package:gym_management_app/core/config/app_config.dart';
import 'package:gym_management_app/features/members/photos/member_photo_providers.dart';
import '../members/photo_fakes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/features/admin_dashboard/providers/dashboard_providers.dart';
import 'package:gym_management_app/features/members/providers/member_overview_providers.dart';
import 'package:gym_management_app/features/visits/check_in_page.dart';
import 'package:gym_management_app/features/visits/today_visits_page.dart';
import 'package:gym_management_app/features/visits/visit_models.dart';
import 'package:gym_management_app/features/visits/visit_repository.dart';

import '../members/member_fakes.dart';
import 'visit_fakes.dart';
import 'visit_test.dart' show visitJson;

void main() {
  testWidgets(
    'check-in results track the visible query and confirmation follows the branch',
    (tester) async {
      final overview = FakeMemberOverviewRepository(FakeMemberRepository());
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.fromValues()),
          memberPhotoStoreProvider.overrideWithValue(MemoryMemberPhotoStore()),
          adminGymIdsProvider.overrideWithValue(['west', 'east']),
          adminGymProvider.overrideWithBuild(
            (_, _) => (userId: 'owner', gymId: 'west'),
          ),
          visitRepositoryProvider.overrideWithValue(FakeVisitRepository()),
          memberOverviewProvider.overrideWith(
            (ref, query) => overview.list('west', query),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: CheckInPage())),
        ),
      );
      final search = find.byType(TextField);
      final button = find.widgetWithText(FilledButton, 'Check in');
      await tester.enterText(search, 'al');
      await tester.pumpAndSettle();
      expect(button, findsOneWidget);
      await tester.enterText(search, 'a');
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      expect(find.text('Type at least two characters.'), findsOneWidget);
      await tester.enterText(search, 'al');
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(CheckInResultCard), findsOneWidget);
      container.read(adminGymProvider.notifier).selectGym('east');
      await tester.pumpAndSettle();
      expect(find.byType(CheckInResultCard), findsNothing);
    },
  );

  testWidgets('today shows the visible range and an older check-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.fromValues()),
          memberPhotoStoreProvider.overrideWithValue(MemoryMemberPhotoStore()),
          adminGymProvider.overrideWithBuild(
            (_, _) => (userId: 'owner', gymId: 'west'),
          ),
          todayVisitsProvider.overrideWith(
            (ref, page) async => TodayVisits.fromJson({
              'total': 2,
              'date': '2026-11-14',
              'overrides': 0,
              'data': [
                {
                  'visit': visitJson(),
                  'member': profileJson(
                    gymId: 'west',
                    firstName: 'Visit $page',
                  ),
                },
              ],
              'pagination': {'page': page, 'limit': 1, 'total': 2},
            }),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: TodayVisitsPage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Showing 1–1 of 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 2–2 of 2'), findsOneWidget);
    expect(find.textContaining('Visit 2'), findsOneWidget);
  });
}
