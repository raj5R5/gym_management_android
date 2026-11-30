import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/features/trainers/data/trainer_failure.dart';
import 'package:gym_management_app/features/trainers/data/trainer_repository.dart';
import 'package:gym_management_app/features/trainers/presentation/trainer_details_page.dart';
import 'package:gym_management_app/features/trainers/providers/trainer_providers.dart';

import '../auth/auth_fakes.dart';
import '../personal_training/pt_fakes.dart';
import 'trainer_fakes.dart';

void main() {
  testWidgets(
    'owner sees a count for 30 days and each dated check-in, including two on one day',
    (tester) async {
      final adapter = CallbackAdapter((r) {
        final base = 'gyms/$gymId/trainers/$trainerId';
        expect(r.method, 'GET');
        if (r.path == base) {
          return jsonResponse(success(trainerJson(gymId: gymId)));
        }
        expect(r.path, '$base/visits');
        expect(r.uri.queryParameters, {'days': '30'});
        return jsonResponse(
          success({
            'days': 30,
            'items': [
              for (final hour in [18, 10])
                {
                  'id': 'v$hour',
                  'visitDate': '2026-11-30',
                  'checkedInAt': '2026-11-30T$hour:00:00Z',
                },
            ],
          }),
        );
      });
      await tester.pumpWidget(
        ptHarness(
          FakePtRepository(),
          const TrainerDetailsPage(trainerId: trainerId, gymId: gymId),
          overrides: [
            trainerRepositoryProvider.overrideWithValue(
              DioTrainerRepository(Dio()..httpClientAdapter = adapter),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Attendance'), 240);
      await tester.pumpAndSettle();
      expect(find.text('2 check-ins in the last 30 days'), findsOneWidget);
      final words = MaterialLocalizations.of(
        tester.element(find.text('Attendance')),
      );
      for (final hour in [18, 10]) {
        final at = DateTime.utc(2026, 11, 30, hour).toLocal();
        expect(
          find.text(
            '${words.formatMediumDate(at)} · ${words.formatTimeOfDay(TimeOfDay.fromDateTime(at))}',
          ),
          findsOneWidget,
        );
      }
    },
  );

  test(
    'empty history and malformed visit records have different results',
    () async {
      DioTrainerRepository repo(List<dynamic> rows) => DioTrainerRepository(
        Dio()
          ..httpClientAdapter = CallbackAdapter(
            (_) => jsonResponse(success({'days': 30, 'items': rows})),
          ),
      );
      expect(await repo([]).visits(gymId, trainerId), isEmpty);
      await expectLater(
        repo([
          {'id': 'v1'},
        ]).visits(gymId, trainerId),
        throwsA(isA<TrainerFailure>()),
      );
    },
  );
}
