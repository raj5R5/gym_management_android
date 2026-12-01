import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/design_tokens.dart';
import '../../../shared/widgets/glass.dart';
import '../data/phone_auth_repository.dart';
import '../models/owner_registration.dart';

/// Full-screen auth forms resize with the keyboard and scroll inside the safe area.
class AuthFormPage extends StatelessWidget {
  const AuthFormPage({
    super.key,
    this.title,
    this.onBack,
    this.backEnabled = true,
    this.maxWidth = 420,
    required this.children,
  });

  final String? title;
  final VoidCallback? onBack;
  final bool backEnabled;
  final double maxWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: title == null
        ? null
        : AppBar(
            title: Text(title!),
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: backEnabled ? onBack : null,
              icon: const BackButtonIcon(),
            ),
          ),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.xxxl,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

class AuthFormPanel extends StatelessWidget {
  const AuthFormPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Glass(
    radius: AppRadii.xxl,
    padding: const EdgeInsets.all(AppSpacing.xl),
    shadow: AppShadow.card,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: children,
    ),
  );
}

class AuthErrorText extends StatelessWidget {
  const AuthErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.busyLabel,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final String busyLabel;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: AppSpacing.lg,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(busyLabel)),
            ],
          )
        : Text(label),
  );
}

class AuthPhoneField extends StatelessWidget {
  const AuthPhoneField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: const ValueKey('phone-number'),
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.phone,
    autofillHints: const [AutofillHints.telephoneNumberNational],
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()-]')),
      LengthLimitingTextInputFormatter(25),
    ],
    decoration: const InputDecoration(
      labelText: 'Mobile number',
      prefixText: '+91 ',
      prefixIcon: Icon(Icons.phone_outlined),
    ),
    validator: validateIndianMobile,
    textInputAction: TextInputAction.done,
    onFieldSubmitted: (_) => onSubmit(),
  );
}

class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.label,
    required this.validator,
    this.focusNode,
    this.autofillHint,
    this.onSubmit,
    this.visibilityName = 'password',
  });

  final TextEditingController controller;
  final bool enabled;
  final String label;
  final FormFieldValidator<String> validator;
  final FocusNode? focusNode;
  final String? autofillHint;
  final VoidCallback? onSubmit;
  final String visibilityName;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    focusNode: widget.focusNode,
    enabled: widget.enabled,
    obscureText: _obscured,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [if (widget.autofillHint != null) widget.autofillHint!],
    textInputAction: widget.onSubmit == null
        ? TextInputAction.next
        : TextInputAction.done,
    validator: widget.validator,
    onFieldSubmitted: widget.onSubmit == null
        ? null
        : (_) => widget.onSubmit!(),
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: _obscured
            ? 'Show ${widget.visibilityName}'
            : 'Hide ${widget.visibilityName}',
        onPressed: widget.enabled
            ? () => setState(() => _obscured = !_obscured)
            : null,
        icon: Icon(
          _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
  );
}

class NewPasswordFields extends StatelessWidget {
  const NewPasswordFields({
    super.key,
    required this.password,
    required this.confirmation,
    required this.enabled,
    required this.onSubmit,
  });

  final TextEditingController password;
  final TextEditingController confirmation;
  final bool enabled;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Column(
    spacing: AppSpacing.md,
    children: [
      AuthPasswordField(
        key: const ValueKey('new-password'),
        controller: password,
        enabled: enabled,
        label: 'New password',
        validator: ownerPasswordError,
        autofillHint: AutofillHints.newPassword,
      ),
      AuthPasswordField(
        key: const ValueKey('confirm-password'),
        controller: confirmation,
        enabled: enabled,
        label: 'Confirm password',
        visibilityName: 'confirmation',
        validator: (value) => value == password.text && password.text.isNotEmpty
            ? null
            : 'Passwords must match.',
        autofillHint: AutofillHints.newPassword,
        onSubmit: onSubmit,
      ),
    ],
  );
}

class AuthCodeForm extends StatefulWidget {
  const AuthCodeForm({
    super.key,
    required this.formKey,
    required this.controller,
    required this.busy,
    required this.submitLabel,
    required this.busyLabel,
    required this.onSubmit,
    required this.resendAt,
    required this.onResend,
    this.error,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController controller;
  final bool busy;
  final String submitLabel;
  final String busyLabel;
  final VoidCallback onSubmit;
  final DateTime? resendAt;
  final VoidCallback onResend;
  final String? error;

  @override
  State<AuthCodeForm> createState() => _AuthCodeFormState();
}

class _AuthCodeFormState extends State<AuthCodeForm> {
  Timer? _ticker;

  int get _secondsLeft {
    final remaining = widget.resendAt
        ?.difference(DateTime.now())
        .inMilliseconds;
    return remaining == null || remaining <= 0 ? 0 : (remaining / 1000).ceil();
  }

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void didUpdateWidget(AuthCodeForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resendAt != oldWidget.resendAt) _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    if (_secondsLeft == 0) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {});
      if (_secondsLeft == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _secondsLeft;
    return Form(
      key: widget.formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          TextFormField(
            key: const ValueKey('otp-code'),
            controller: widget.controller,
            enabled: !widget.busy,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            style: AppType.title.copyWith(letterSpacing: AppSpacing.xs),
            decoration: const InputDecoration(
              labelText: 'Code',
              prefixIcon: Icon(Icons.sms_outlined),
            ),
            validator: (value) => RegExp(r'^\d{4,8}$').hasMatch(value ?? '')
                ? null
                : 'Enter the code from the SMS.',
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => widget.onSubmit(),
          ),
          if (widget.error case final error?) AuthErrorText(error),
          AuthSubmitButton(
            label: widget.submitLabel,
            busyLabel: widget.busyLabel,
            busy: widget.busy,
            onPressed: widget.onSubmit,
          ),
          TextButton(
            key: const ValueKey('resend-code'),
            onPressed: widget.busy || left > 0 ? null : widget.onResend,
            child: Text(left > 0 ? 'Resend in ${left}s' : 'Resend code'),
          ),
        ],
      ),
    );
  }
}
