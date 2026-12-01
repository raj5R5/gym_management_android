import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/design_tokens.dart';
import '../../account_privacy/privacy_support_page.dart';
import '../data/auth_failure.dart';
import '../data/phone_auth_repository.dart';
import '../providers/session_controller.dart';
import 'auth_form_widgets.dart';

enum _Step { phone, code, password }

class PhonePasswordResetPage extends ConsumerStatefulWidget {
  const PhonePasswordResetPage({super.key});

  @override
  ConsumerState<PhonePasswordResetPage> createState() =>
      _PhonePasswordResetPageState();
}

class _PhonePasswordResetPageState
    extends ConsumerState<PhonePasswordResetPage> {
  final _phoneForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  _Step _step = _Step.phone;
  String? _digits;
  String? _error;
  DateTime? _resendAt;
  bool _busy = false;

  @override
  void dispose() {
    for (final controller in [_phone, _code, _password, _confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _go(_Step step, {String? error}) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = error;
    });
  }

  void _back() {
    if (_busy) return;
    switch (_step) {
      case _Step.phone:
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.login);
        }
      case _Step.code:
        _go(_Step.phone);
      case _Step.password:
        _go(_Step.code);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on PhoneAuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'INVALID_OTP') {
        _code.clear();
        _go(_Step.code, error: failure.message);
      } else {
        setState(() {
          _error = failure.message;
          if (failure.retryAfterSeconds case final wait?) {
            _resendAt = DateTime.now().add(Duration(seconds: wait));
          }
        });
      }
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submitPhone() {
    if (_busy || !_phoneForm.currentState!.validate()) return;
    final digits = indianMobileDigits(_phone.text)!;
    if (digits == _digits) {
      _go(_Step.code);
    } else {
      _sendCode(digits);
    }
  }

  Future<void> _sendCode(String digits) => _run(() async {
    final sent = await ref
        .read(phoneAuthRepositoryProvider)
        .requestPasswordReset(digits);
    if (!mounted) return;
    if (digits != _digits) {
      _password.clear();
      _confirmation.clear();
    }
    _digits = digits;
    _code.clear();
    _resendAt = DateTime.now().add(sent.resendAfter);
    _go(_Step.code);
  });

  void _submitCode() {
    if (_busy || !_codeForm.currentState!.validate()) return;
    _go(_Step.password);
  }

  Future<void> _confirm() async {
    if (_busy || !_passwordForm.currentState!.validate()) return;
    await _run(() async {
      final response = await ref
          .read(phoneAuthRepositoryProvider)
          .confirmPasswordReset(
            phone: _digits!,
            code: _code.text,
            password: _password.text,
          );
      if (!mounted) return;
      await ref.read(sessionControllerProvider.notifier).adoptSignIn(response);
      if (mounted) TextInput.finishAutofillContext();
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && _step == _Step.phone,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: AuthFormPage(
        key: ValueKey(_step),
        title: 'Reset password',
        backEnabled: !_busy,
        onBack: _back,
        children: [
          AuthFormPanel(
            children: switch (_step) {
              _Step.phone => _phoneFields(),
              _Step.code => _codeFields(),
              _Step.password => _passwordFields(),
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          PrivacySupportLink(enabled: !_busy),
        ],
      ),
    ),
  );

  List<Widget> _phoneFields() => [
    Text(
      'Your mobile number',
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    Form(
      key: _phoneForm,
      child: AuthPhoneField(
        controller: _phone,
        enabled: !_busy,
        onSubmit: _submitPhone,
      ),
    ),
    if (_error case final error?) AuthErrorText(error),
    ValueListenableBuilder(
      valueListenable: _phone,
      builder: (_, value, _) => AuthSubmitButton(
        label: _digits != null && _digits == indianMobileDigits(value.text)
            ? 'Continue'
            : 'Send code',
        busyLabel: 'Requesting code…',
        busy: _busy,
        onPressed: _submitPhone,
      ),
    ),
    TextButton(
      onPressed: _busy ? null : () => context.push(AppRoutes.passwordRecovery),
      child: const Text('Use email instead'),
    ),
  ];

  List<Widget> _codeFields() => [
    Text(
      'Enter the SMS code',
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    Text(
      'If +91 $_digits has a verified account, you’ll receive a code by SMS.',
    ),
    AuthCodeForm(
      formKey: _codeForm,
      controller: _code,
      busy: _busy,
      submitLabel: 'Continue',
      busyLabel: 'Requesting code…',
      onSubmit: _submitCode,
      resendAt: _resendAt,
      onResend: () => _sendCode(_digits!),
      error: _error,
    ),
  ];

  List<Widget> _passwordFields() => [
    Text(
      'Set a new password',
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    Form(
      key: _passwordForm,
      child: NewPasswordFields(
        password: _password,
        confirmation: _confirmation,
        enabled: !_busy,
        onSubmit: _confirm,
      ),
    ),
    if (_error case final error?) AuthErrorText(error),
    AuthSubmitButton(
      label: 'Reset password and log in',
      busyLabel: 'Resetting password…',
      busy: _busy,
      onPressed: _confirm,
    ),
  ];
}
