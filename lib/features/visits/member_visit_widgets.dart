import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/design_tokens.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import '../members/models/member_models.dart';
import '../members/providers/member_overview_providers.dart';
import 'visit_repository.dart';
import '../../shared/widgets/page_section.dart';

/// Checks [member] in now. When their membership is not active, asks before
/// checking them in anyway. Reports the result in a snackbar.
Future<void> checkInMember(
  BuildContext context,
  WidgetRef ref,
  MemberProfile member, {
  bool override = false,
}) async {
  final gym = ref.read(adminGymProvider);
  if (gym == null) return;
  final messenger = ScaffoldMessenger.of(context);
  // The page may close while the request runs; keep the container, not ref.
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final result = await container
        .read(visitRepositoryProvider)
        .checkIn(gym.gymId, member.id, override: override);
    HapticFeedback.mediumImpact();
    container
      ..invalidate(memberVisitHistoryProvider(member.id))
      ..invalidate(todayVisitsProvider)
      ..invalidate(memberOverviewProvider)
      ..invalidate(dashboardProvider);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.alreadyCheckedIn
              ? '${member.firstName} already checked in today'
              : '${member.firstName} checked in',
        ),
      ),
    );
  } on MembershipNotActive catch (refusal) {
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(refusal.title),
        content: Text(refusal.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Don't check in"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Check in anyway'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await checkInMember(context, ref, member, override: true);
    }
  } on VisitFailure catch (failure) {
    messenger.showSnackBar(SnackBar(content: Text(failure.message)));
  }
}

/// Visits on the member page: last visit, last 30 days, check-in and QR card.
class MemberVisitsCard extends ConsumerStatefulWidget {
  const MemberVisitsCard({super.key, required this.member});
  final MemberProfile member;
  @override
  ConsumerState<MemberVisitsCard> createState() => _MemberVisitsCardState();
}

class _MemberVisitsCardState extends ConsumerState<MemberVisitsCard> {
  bool _busy = false;

  Future<void> _checkIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await checkInMember(context, ref, widget.member);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = ref.watch(memberVisitHistoryProvider(widget.member.id));
    final data = history.asData?.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: PlainBlock(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Visits', style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (history.isLoading && data == null)
              const LinearProgressIndicator(minHeight: 2)
            else if (history.hasError)
              Row(
                children: [
                  const Expanded(child: Text('Visits could not be loaded.')),
                  TextButton(
                    onPressed: () => ref.invalidate(
                      memberVisitHistoryProvider(widget.member.id),
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              )
            else if (data != null) ...[
              Row(
                children: [
                  Expanded(
                    child: _Figure(
                      label: 'Last visit',
                      value: data.lastVisitLabel,
                    ),
                  ),
                  Expanded(
                    child: _Figure(
                      label: 'Last 30 days',
                      value:
                          '${data.visitsLast30Days} ${data.visitsLast30Days == 1 ? 'visit' : 'visits'}',
                    ),
                  ),
                ],
              ),
              if (data.visits.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Recent: ${data.visits.take(5).map((visit) => visit.visitDate.substring(5).split('-').reversed.join('/')).join(', ')}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _checkIn,
                  icon: const Icon(Icons.login),
                  label: const Text('Check in now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      Text(value, style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}
