import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/features/leads/lead_widgets.dart';
import 'package:gym_management_app/features/members/models/member_overview.dart';
import 'package:gym_management_app/features/members/providers/member_overview_providers.dart';

import '../members/member_fakes.dart';

void main() {
  testWidgets(
    'member search explains empty and failed searches and scrolls to the last match above the keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var fail = true;
      MemberOverviewRow? selected;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memberOverviewProvider.overrideWith((ref, query) async {
              if (query.search == 'retry' && fail) throw StateError('offline');
              final rows = [
                if (query.search == 'retry')
                  for (var i = 1; i <= 8; i++)
                    FakeMemberOverviewRepository.row(
                      gymId: 'g',
                      firstName: 'Match $i',
                    ),
              ];
              return MemberOverviewPage.fromJson({
                'calendar': {'timezone': 'UTC'},
                'counts': {
                  for (final filter in MemberOverviewFilter.values)
                    filter.name: 0,
                },
                'duesTotalPaise': 0,
                'data': rows,
                'pagination': {'page': 1, 'limit': 8, 'total': rows.length},
              });
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    selected = await showDialog<MemberOverviewRow>(
                      context: context,
                      builder: (_) =>
                          const MemberPickerDialog(title: 'Choose member'),
                    );
                  },
                  child: const Text('Choose'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      final search = find.byType(TextField);
      expect(find.text('Type at least two characters.'), findsOneWidget);
      await tester.enterText(search, 'xx');
      await tester.pumpAndSettle();
      expect(find.text('No matching members.'), findsOneWidget);
      await tester.enterText(search, 'retry');
      await tester.pumpAndSettle();
      expect(find.text('Members could not be loaded.'), findsOneWidget);
      fail = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      final position = tester.getTopLeft(search);
      final last = find.textContaining('Match 8');
      await tester.scrollUntilVisible(
        last,
        90,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await Scrollable.ensureVisible(tester.element(last), alignment: .5);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(search), position);
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(selected?.member.firstName, 'Match 8');
    },
  );
}
