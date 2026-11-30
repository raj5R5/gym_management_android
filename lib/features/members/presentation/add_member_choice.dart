import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/design_tokens.dart';

/// Add member asks first: a new member joining today, or one already in the
/// gym's register who joined before the gym used the app.
Future<void> showAddMemberChoice(BuildContext context, String gymId) async {
  final existing = await showModalBottomSheet<bool>(
    context: context,
    // Above the app's tab bar, not behind it.
    useRootNavigator: true,
    showDragHandle: true,
    // Scrolls on small screens and with large text.
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add member', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            _Choice(
              key: const ValueKey('add-new-member'),
              icon: Icons.person_add_outlined,
              title: 'New member',
              detail: 'Joining today. Their plan starts now.',
              onTap: () => Navigator.of(sheet).pop(false),
            ),
            const SizedBox(height: AppSpacing.sm),
            _Choice(
              key: const ValueKey('add-existing-member'),
              icon: Icons.history_edu_outlined,
              title: 'Existing member',
              detail:
                  'Already in your register. Enter when their plan started and what they paid.',
              onTap: () => Navigator.of(sheet).pop(true),
            ),
          ],
        ),
      ),
    ),
  );
  if (existing == null || !context.mounted) return;
  final gym = Uri.encodeQueryComponent(gymId);
  context.push(
    '${AppRoutes.members}/new?gymId=$gym${existing ? '&existing=1' : ''}',
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });
  final IconData icon;
  final String title, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(detail),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
