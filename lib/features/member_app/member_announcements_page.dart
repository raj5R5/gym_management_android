import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/app_routes.dart';
import '../../app/theme/design_tokens.dart';
import '../../shared/widgets/glass.dart';
import '../../shared/widgets/page_section.dart';
import '../announcements/announcement_models.dart';
import '../announcements/announcements.dart';
import '../auth/models/auth_models.dart';
import '../auth/models/session_state.dart';
import '../auth/providers/session_controller.dart';
import 'member_home.dart';

class MemberAnnouncementsCard extends ConsumerWidget {
  const MemberAnnouncementsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gymId = ref.watch(memberGymIdProvider);
    if (gymId == null) return const SizedBox.shrink();
    return AnnouncementsCard(
      route: AppRoutes.memberAnnouncementsFor(gymId),
      child: _AnnouncementFeed(
        provider: memberAnnouncementsProvider(gymId),
        preview: true,
      ),
    );
  }
}

class AnnouncementsCard extends StatelessWidget {
  const AnnouncementsCard({
    super.key,
    required this.route,
    required this.child,
  });
  final String route;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: GlassCard(
        child: PageSection(
          top: 0,
          title: 'Announcements',
          trailing: TextButton(
            onPressed: () => context.push(route),
            child: const Text('See all'),
          ),
          children: [child],
        ),
      ),
    );
  }
}

class MemberAnnouncementsPage extends ConsumerWidget {
  const MemberAnnouncementsPage({super.key, required this.gymId})
    : trainer = false;
  const MemberAnnouncementsPage.trainer({super.key, required this.gymId})
    : trainer = true;
  final String gymId;
  final bool trainer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = trainer ? ref.watch(sessionControllerProvider) : null;
    final allowed = trainer
        ? session is SessionAuthenticated &&
              session.identity.hasActiveGymRole(gymId, AuthRole.trainer)
        : ref.watch(memberGymsProvider).any((g) => g.gymId == gymId);
    final provider = trainer
        ? trainerAnnouncementsProvider(gymId)
        : memberAnnouncementsProvider(gymId);
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      body: SafeArea(
        child: allowed
            ? RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(provider);
                  try {
                    await ref.read(provider.future);
                  } on AnnouncementFailure {
                    // The feed renders the error and its retry action.
                  }
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [_AnnouncementFeed(provider: provider)],
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _AnnouncementFeed extends ConsumerWidget {
  const _AnnouncementFeed({required this.provider, this.preview = false});
  final FutureProvider<List<MemberAnnouncement>> provider;
  final bool preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(provider)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Column(
            children: [
              Text(
                error is AnnouncementFailure
                    ? error.message
                    : 'Could not load announcements.',
              ),
              TextButton(
                onPressed: () => ref.invalidate(provider),
                child: const Text('Try again'),
              ),
            ],
          ),
          data: (items) => AnnouncementRows(items: items, preview: preview),
        );
  }
}

class AnnouncementRows extends StatelessWidget {
  const AnnouncementRows({
    super.key,
    required this.items,
    required this.preview,
  });
  final List<MemberAnnouncement> items;
  final bool preview;

  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const Text('No announcements yet.')
      : SeparatedRows(
          children: [
            for (final item in preview ? items.take(3) : items)
              _Entry(item: item, preview: preview),
          ],
        );
}

class _Entry extends StatelessWidget {
  const _Entry({required this.item, required this.preview});
  final MemberAnnouncement item;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: theme.textTheme.titleSmall),
          Text(
            MaterialLocalizations.of(context).formatMediumDate(item.sentAt),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.body,
            maxLines: preview ? 3 : null,
            overflow: preview ? TextOverflow.ellipsis : null,
          ),
        ],
      ),
    );
  }
}
