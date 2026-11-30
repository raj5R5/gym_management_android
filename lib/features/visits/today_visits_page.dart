import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/design_tokens.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import '../members/photos/member_photo_widgets.dart';
import '../members/presentation/member_components.dart';
import '../members/providers/member_providers.dart';
import 'visit_models.dart';
import 'visit_repository.dart';
import '../../shared/widgets/page_section.dart';
import '../../shared/widgets/card_reveal.dart';

class TodayVisitsPage extends ConsumerStatefulWidget {
  const TodayVisitsPage({super.key});
  @override
  ConsumerState<TodayVisitsPage> createState() => _TodayVisitsState();
}

class _TodayVisitsState extends ConsumerState<TodayVisitsPage> {
  int _page = 1;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.listen(adminGymProvider, (_, _) => setState(() => _page = 1));
    final provider = todayVisitsProvider(_page);
    final state = ref.watch(provider);
    final gym = ref.watch(adminGymProvider);
    final data = state.asData?.value;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(todayVisitsProvider);
        try {
          await ref.read(provider.future);
        } catch (_) {}
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Today’s check-ins', style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          if (data != null)
            Text(
              data.overrides == 0
                  ? '${data.total} ${data.total == 1 ? 'visit' : 'visits'}'
                  : '${data.total} visits · ${data.overrides} without an active membership',
              style: theme.textTheme.bodyMedium,
            ),
          const SizedBox(height: AppSpacing.md),
          if (state.isLoading && data == null)
            const Center(child: CircularProgressIndicator())
          else if (state.hasError)
            Column(
              children: [
                Text(
                  state.error is VisitFailure
                      ? (state.error! as VisitFailure).message
                      : 'Check-ins could not be loaded.',
                ),
                TextButton(
                  onPressed: () => ref.invalidate(todayVisitsProvider),
                  child: const Text('Retry'),
                ),
              ],
            )
          else if (data != null && data.rows.isEmpty)
            const PlainBlock(
              child: Text(
                'Nobody has checked in yet today. Members can scan the gym QR, or you can search by name to check them in.',
              ),
            )
          else if (data != null && gym != null) ...[
            Text(
              'Showing ${(data.pagination.page - 1) * data.pagination.limit + 1}–${(data.pagination.page - 1) * data.pagination.limit + data.rows.length} of ${data.total}',
            ),
            SeparatedRows(
              indent: 56,
              children: [
                for (final row in data.rows)
                  Builder(
                    builder: (tileContext) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => pushFromCard(
                        tileContext,
                        memberPath(scopeFor(gym, row.member.id)),
                      ),
                      leading: ExcludeSemantics(
                        child: MemberPhotoAvatar(
                          member: row.member,
                          radius: 20,
                        ),
                      ),
                      title: Text(row.member.name),
                      subtitle: Text(
                        [
                          row.member.memberCode,
                          if (row.visit.method == VisitMethod.qr) 'QR',
                          if (row.visit.override) 'No active membership',
                        ].join(' · '),
                        style: row.visit.override
                            ? const TextStyle(color: AppPalette.amber)
                            : null,
                      ),
                      trailing: Text(
                        TimeOfDay.fromDateTime(
                          row.visit.checkedInAt,
                        ).format(context),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (data != null)
            PageControls(
              page: _page,
              total: data.pagination.total,
              previous: data.pagination.hasPrevious
                  ? () => setState(() => _page--)
                  : null,
              next: data.pagination.hasNext
                  ? () => setState(() => _page++)
                  : null,
            ),
        ],
      ),
    );
  }
}
