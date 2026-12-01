import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/design_tokens.dart';
import '../../../shared/widgets/iron_hero.dart';
import '../../account_privacy/privacy_support_page.dart';
import 'auth_form_widgets.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) => AuthFormPage(
    children: [
      const IronHero(title: 'Welcome.', eyebrow: 'MuscleDesk'),
      const SizedBox(height: AppSpacing.xxl),
      AuthFormPanel(
        children: [
          FilledButton(
            onPressed: () => context.push(AppRoutes.login),
            child: const Text('Log in'),
          ),
          OutlinedButton(
            onPressed: () => context.push(AppRoutes.signup),
            child: const Text('Sign up'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
      const PrivacySupportLink(),
    ],
  );
}
