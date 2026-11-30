import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/navigation/form_navigation_guard.dart';
import 'package:gym_management_app/core/config/app_config.dart';
import 'package:gym_management_app/features/admin_dashboard/providers/dashboard_providers.dart';
import 'package:gym_management_app/features/gym_settings/gym_settings.dart';
import 'package:gym_management_app/features/gym_settings/gym_settings_page.dart';
import 'package:gym_management_app/features/owner_profile/owner_profile.dart';
import 'package:gym_management_app/features/receipts/upi_collect.dart';

import 'gym_settings_fakes.dart';

void main() {
  testWidgets(
    'Save reveals the first invalid setting and unsaved values guard branch exits',
    (tester) async {
      final settings = FakeGymSettingsRepository(
        settings: const GymSettings(timezone: null, timezoneConfigured: false),
      );
      final container = ProviderContainer(
        overrides: [
          adminGymProvider.overrideWithBuild(
            (_, _) => (gymId: 'g1', userId: 'owner'),
          ),
          gymSettingsRepositoryProvider.overrideWithValue(settings),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: GymSettingsPage())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('upiId')));
      await tester.enterText(find.byKey(const ValueKey('upiId')), 'test@upi');
      await tester.ensureVisible(find.text('Save settings'));
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose your gym’s timezone').hitTestable(),
        findsOneWidget,
      );
      expect(
        tester.widget<DropdownButtonFormField<String>>(
          find.byKey(const ValueKey('timezone')),
        ),
        isNotNull,
      );
      expect(settings.updates, isEmpty);
      final allowed = container.read(formNavigationGuardProvider).allowExit();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(await allowed, isFalse);
      expect(find.text('test@upi'), findsOneWidget);
    },
  );

  testWidgets(
    'UPI collection retries a settings failure before offering setup',
    (tester) async {
      final settings = FakeGymSettingsRepository()
        ..failure = const GymSettingsFailure('Offline');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(AppConfig.fromValues()),
            adminGymProvider.overrideWithBuild(
              (_, _) => (gymId: 'g1', userId: 'owner'),
            ),
            ownerProfileProvider.overrideWith((ref) async => null),
            gymSettingsRepositoryProvider.overrideWithValue(settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showUpiCollect(
                    context,
                    amountPaise: 10000,
                    memberName: 'Alex',
                    memberCode: 'A1',
                    planName: 'Monthly',
                  ),
                  child: const Text('Collect'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Collect'));
      await tester.pumpAndSettle();
      expect(find.text('Add UPI ID'), findsNothing);
      expect(find.text('Gym settings could not be loaded.'), findsOneWidget);
      settings.failure = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Add UPI ID'), findsOneWidget);
    },
  );
}
