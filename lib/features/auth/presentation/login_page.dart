import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/design_tokens.dart';
import '../../../shared/widgets/iron_hero.dart';
import '../../account_privacy/privacy_support_page.dart';
import '../data/auth_failure.dart';
import '../data/phone_auth_repository.dart';
import '../models/owner_registration.dart';
import '../models/session_state.dart';
import '../providers/session_controller.dart';
import 'auth_form_widgets.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || ref.read(sessionControllerProvider) is SessionLoading) {
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final identifier = _identifier.text.trim();
    final isEmail = identifier.contains('@');
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .login(
            email: isEmail ? identifier : null,
            phone: isEmail ? null : indianMobileDigits(identifier)!,
            password: _password.text,
          );
      if (mounted) TextInput.finishAutofillContext();
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy =
        _submitting || ref.watch(sessionControllerProvider) is SessionLoading;
    return PopScope(
      canPop: !busy,
      child: AuthFormPage(
        title: 'Log in',
        backEnabled: !busy,
        onBack: () {
          if (busy) return;
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRoutes.welcome);
          }
        },
        children: [
          const IronHero(title: 'Back in control.', eyebrow: 'MuscleDesk'),
          const SizedBox(height: AppSpacing.xxl),
          AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Form(
              key: _formKey,
              child: AuthFormPanel(
                children: [
                  TextFormField(
                    controller: _identifier,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Phone number or email',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    autocorrect: false,
                    enableSuggestions: false,
                    validator: (value) {
                      final identifier = value?.trim() ?? '';
                      if (identifier.isEmpty) {
                        return 'Enter your phone number or email.';
                      }
                      return identifier.contains('@')
                          ? ownerEmailError(identifier)
                          : validateIndianMobile(identifier);
                    },
                    onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                  ),
                  AuthPasswordField(
                    controller: _password,
                    focusNode: _passwordFocus,
                    enabled: !busy,
                    label: 'Password',
                    autofillHint: AutofillHints.password,
                    validator: (value) => value == null || value.isEmpty
                        ? 'Enter your password.'
                        : null,
                    onSubmit: _submit,
                  ),
                  if (_error case final error?) AuthErrorText(error),
                  AuthSubmitButton(
                    label: 'Log in',
                    busyLabel: 'Logging in…',
                    busy: busy,
                    onPressed: _submit,
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => context.push(AppRoutes.phonePasswordReset),
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: busy ? null : () => context.go(AppRoutes.activate),
            child: const Text('Activate with gym code'),
          ),
          PrivacySupportLink(enabled: !busy),
        ],
      ),
    );
  }
}
