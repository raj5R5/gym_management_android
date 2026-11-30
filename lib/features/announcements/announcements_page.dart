import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/app_routes.dart';
import '../../app/theme/design_tokens.dart';
import '../../shared/widgets/confirm_dialog.dart';
import '../admin_dashboard/models/dashboard_models.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import '../visits/visit_repository.dart';
import 'announcement_forms.dart';
import 'announcement_models.dart';
import 'announcements.dart';
import 'holiday_notice.dart';

class AnnouncementsPage extends ConsumerWidget {
  const AnnouncementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gym = ref.watch(adminGymProvider);
    final state = ref.watch(ownerAnnouncementsProvider);
    void reload() => ref.invalidate(ownerAnnouncementsProvider);
    return _OwnerList(
      title: 'Announcements',
      action: 'New announcement',
      reload: reload,
      add: gym == null
          ? null
          : () async {
              final added = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => AnnouncementForm(gym: gym)),
              );
              if (added == true && context.mounted) reload();
            },
      children: state.when(
        loading: () => const [LinearProgressIndicator()],
        error: (error, _) => [_LoadError(error: error, retry: reload)],
        data: (items) => [
          if (items.isEmpty) const Text('No announcements yet.'),
          for (final item in items)
            _AnnouncementTile(
              item: item,
              cancel: gym == null
                  ? null
                  : _CancelAction(
                      gym: gym,
                      title: item.title,
                      holiday: false,
                      id: item.id,
                    ),
            ),
        ],
      ),
    );
  }
}

class _AnnouncementTile extends StatelessWidget {
  const _AnnouncementTile({required this.item, this.cancel});
  final Announcement item;
  final Widget? cancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final words = MaterialLocalizations.of(context);
    final at = item.sentAt ?? item.sendAt;
    final status = switch (item.status) {
      AnnouncementStatus.scheduled => 'Scheduled',
      AnnouncementStatus.sending => 'Sending',
      AnnouncementStatus.sent =>
        item.recipientCount == null
            ? 'Sent'
            : 'Sent to ${item.recipientCount} ${item.recipientCount == 1 ? 'recipient' : 'recipients'}',
      AnnouncementStatus.cancelled => 'Cancelled',
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      textColor: item.status == AnnouncementStatus.cancelled
          ? theme.colorScheme.onSurfaceVariant
          : null,
      title: Text(item.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.body),
          Text('${item.audience.label} · $status'),
          Text(
            '${words.formatMediumDate(at)} · ${words.formatTimeOfDay(TimeOfDay.fromDateTime(at))}',
          ),
          if (item.status == AnnouncementStatus.scheduled && cancel != null)
            cancel!,
        ],
      ),
    );
  }
}

class HolidaysPage extends ConsumerWidget {
  const HolidaysPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gym = ref.watch(adminGymProvider);
    final state = ref.watch(ownerHolidaysProvider);
    final visits = ref.watch(todayVisitsProvider(1));
    final date = visits.asData?.value?.date;
    final today = date == null ? null : CalendarDate.parse(date).value;
    void reload() => ref.invalidate(ownerHolidaysProvider);
    return _OwnerList(
      title: 'Holidays',
      action: 'Add holiday',
      reload: () {
        reload();
        ref.invalidate(todayVisitsProvider);
      },
      add: gym == null || today == null
          ? null
          : () async {
              final added = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => HolidayForm(gym: gym, today: today),
                ),
              );
              if (added == true && context.mounted) {
                reload();
                ref.invalidate(ownerAnnouncementsProvider);
              }
            },
      children: [
        if (visits.hasError)
          _LoadError(
            error: 'The current gym date could not be loaded.',
            retry: () => ref.invalidate(todayVisitsProvider),
          ),
        ...state.when(
          loading: () => const [LinearProgressIndicator()],
          error: (error, _) => [_LoadError(error: error, retry: reload)],
          data: (items) => [
            if (items.isEmpty) const Text('No holidays yet.'),
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.title),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(holidayDates(item)),
                    if (item.extendPlans)
                      Text('${item.extendedCount} plans extended'),
                    if (gym != null && today != null && item.canCancel(today))
                      _CancelAction(
                        gym: gym,
                        title: item.title,
                        holiday: true,
                        id: item.id,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _OwnerList extends StatelessWidget {
  const _OwnerList({
    required this.title,
    required this.action,
    required this.add,
    required this.reload,
    required this.children,
  });
  final String title, action;
  final VoidCallback? add;
  final VoidCallback reload;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async => reload(),
    child: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.dashboard),
            ),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: add,
          icon: const Icon(Icons.add),
          label: Text(action),
        ),
        const SizedBox(height: AppSpacing.md),
        ...children,
      ],
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.retry});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        error is AnnouncementFailure
            ? (error as AnnouncementFailure).message
            : error is String
            ? error as String
            : 'Could not load the list.',
      ),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );
}

class _CancelAction extends ConsumerStatefulWidget {
  const _CancelAction({
    required this.gym,
    required this.title,
    required this.holiday,
    required this.id,
  });
  final AdminGymContext gym;
  final String title, id;
  final bool holiday;

  @override
  ConsumerState<_CancelAction> createState() => _CancelActionState();
}

class _CancelActionState extends ConsumerState<_CancelAction> {
  bool busy = false;

  Future<void> _cancel() async {
    if (busy) return;
    final item = widget;
    final kind = item.holiday ? 'holiday' : 'announcement';
    final confirmed = await showConfirmDialog(
      context,
      title: 'Cancel this $kind?',
      message: item.title,
      confirmLabel: 'Cancel $kind',
      keepLabel: 'Keep $kind',
      destructive: true,
    );
    if (!confirmed || !mounted || ref.read(adminGymProvider) != item.gym) {
      return;
    }
    final repo = ref.read(announcementsRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      if (item.holiday) {
        await repo.cancelHoliday(item.gym.gymId, item.id);
      } else {
        await repo.cancelAnnouncement(item.gym.gymId, item.id);
      }
    } on AnnouncementFailure catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      // Reload after a conflict too: a scheduled send may have just gone out.
      if (item.holiday) {
        container.invalidate(ownerHolidaysProvider);
      } else {
        container.invalidate(ownerAnnouncementsProvider);
      }
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: busy ? null : _cancel, child: const Text('Cancel'));
}
