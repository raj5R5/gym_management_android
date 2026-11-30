import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/features/admin_dashboard/providers/dashboard_providers.dart';
import 'package:gym_management_app/features/expenses/expenses.dart';
import 'package:gym_management_app/features/expenses/expenses_page.dart';

import 'expense_fakes.dart';

class _Expenses extends FakeExpenseRepository {
  final pending = Completer<void>();
  final writes = <String>[];
  final reads = <ExpensePeriod>[];

  @override
  Future<ExpensePage> list(String gymId, ExpensePeriod period) async {
    reads.add(period);
    return ExpensePage.fromJson({
      'from': '2026-11-01',
      'to': '2026-11-30',
      'totalPaise': 5100,
      'byCategory': [],
      'data': [
        {
          'id': 'expense-${period.page}',
          'category': 'rent',
          'amountPaise': 100,
          'spentOn': '2026-11-07',
          'paymentMethod': 'cash',
          'note': 'Note for page ${period.page}',
        },
      ],
      'pagination': {'page': period.page, 'limit': 50, 'total': 51},
    });
  }

  @override
  Future<void> create(
    String gymId, {
    required ExpenseCategory category,
    required int amountPaise,
    required String spentOn,
    required String paymentMethod,
    String? note,
  }) {
    writes.add(gymId);
    return pending.future;
  }
}

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester,
    _Expenses repository,
  ) async {
    final container = ProviderContainer(
      overrides: [
        adminGymIdsProvider.overrideWithValue(['west', 'east']),
        adminGymProvider.overrideWithBuild(
          (_, _) => (userId: 'owner', gymId: 'west'),
        ),
        expenseRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => const ExpensesPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('expense form covers the shell and rejects a changed branch', (
    tester,
  ) async {
    final repository = _Expenses();
    final container = await mount(tester, repository);
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    final sheet = tester.element(find.byType(AddExpenseSheet));
    expect(Navigator.of(sheet), same(Navigator.of(sheet, rootNavigator: true)));
    await tester.enterText(find.byKey(const ValueKey('expense-amount')), '20');
    container.read(adminGymProvider.notifier).selectGym('east');
    await tester.ensureVisible(find.text('Save expense'));
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Branch changed'), findsOneWidget);
    expect(repository.writes, isEmpty);
  });

  testWidgets(
    'back and barrier cannot dismiss a pending expense and success refreshes entries',
    (tester) async {
      final repository = _Expenses();
      await mount(tester, repository);
      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('expense-amount')),
        '20',
      );
      await tester.ensureVisible(find.text('Save expense'));
      await tester.tap(find.text('Save expense'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(2, 2));
      await tester.pump();
      expect(find.byType(AddExpenseSheet), findsOneWidget);
      expect(repository.writes, ['west']);
      final reads = repository.reads.length;
      repository.pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AddExpenseSheet), findsNothing);
      expect(repository.reads.length, greaterThan(reads));
    },
  );

  testWidgets(
    'second expense page shows its note and month changes reset paging',
    (tester) async {
      final repository = _Expenses();
      await mount(tester, repository);
      await tester.ensureVisible(find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Rent · Note for page 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove expense'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Note for page 2'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep expense'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Previous month'));
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(repository.reads.last.page, 1);
      expect(repository.reads.last.from, isNotNull);
    },
  );
}
