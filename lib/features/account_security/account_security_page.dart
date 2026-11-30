import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/app_routes.dart';
import '../../app/theme/design_tokens.dart';
import '../../shared/widgets/confirm_dialog.dart';
import '../../shared/widgets/page_section.dart';
import '../auth/models/owner_registration.dart';
import '../auth/models/session_state.dart';
import '../auth/providers/session_controller.dart';
import '../auth/data/phone_auth_repository.dart'
    show indianMobileDigits, validateIndianMobile;
import '../../core/push/push_registrar.dart';
import 'account_security.dart';

/// Phone, email, password and signed-in devices for the account.
class AccountSecurityPage extends ConsumerWidget {
  const AccountSecurityPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final session = ref.watch(sessionControllerProvider);
    final user = session is SessionAuthenticated ? session.identity.user : null;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go(AppRoutes.more),
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(
              child: Text(
                'Sign-in & security',
                style: theme.textTheme.titleLarge,
              ),
            ),
          ],
        ),
        if (user != null) ...[
          PageSection(
            title: 'Phone number',
            top: AppSpacing.lg,
            children: [
              _PhoneNumber(phone: user.phoneVerified ? user.phone : null),
            ],
          ),
          PageSection(
            title: 'Email',
            children: [
              if (user.email == null)
                Text(
                  'No email on this account. You can add one in Owner profile.',
                  style: theme.textTheme.bodyMedium,
                )
              else ...[
                Text(user.email!, style: theme.textTheme.bodyLarge),
                const SizedBox(height: AppSpacing.sm),
                if (user.emailVerified)
                  const Row(
                    children: [
                      Icon(Icons.verified_outlined, size: 18),
                      SizedBox(width: AppSpacing.sm),
                      Text('Verified'),
                    ],
                  )
                else
                  const _VerifyEmail(),
              ],
            ],
          ),
          if (user.hasPassword)
            const PageSection(title: 'Password', children: [_ChangePassword()]),
          const PageSection(
            title: 'Notifications',
            children: [_TestNotification()],
          ),
          const PageSection(title: 'Signed-in devices', children: [_Devices()]),
        ],
      ],
    );
  }
}

class _VerifyEmail extends ConsumerStatefulWidget {
  const _VerifyEmail();
  @override
  ConsumerState<_VerifyEmail> createState() => _VerifyEmailState();
}

class _VerifyEmailState extends ConsumerState<_VerifyEmail> {
  final _code = TextEditingController();
  bool _sent = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function(AccountSecurityRepository) action, {
    bool sending = false,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(container.read(accountSecurityRepositoryProvider));
      if (!mounted) return;
      if (sending) {
        setState(() => _sent = true);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Email verified.')));
        // Reload the account so "Verified" shows everywhere.
        await container
            .read(sessionControllerProvider.notifier)
            .refreshSession();
      }
    } on AccountSecurityFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _sent
              ? 'We emailed you a 6-digit code. It expires in 15 minutes.'
              : 'Not verified yet. Verifying makes sure password recovery reaches you.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: _sent ? null : AppPalette.amber,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_sent) ...[
          TextField(
            key: const ValueKey('verification-code'),
            controller: _code,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Code from the email',
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    if (_code.text.length != 6) {
                      setState(() => _error = 'Enter the 6-digit code.');
                      return;
                    }
                    _run((repo) => repo.confirmVerification(_code.text));
                  },
            child: const Text('Verify email'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run((repo) => repo.sendVerification(), sending: true),
            child: const Text('Send a new code'),
          ),
        ] else
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run((repo) => repo.sendVerification(), sending: true),
            icon: const Icon(Icons.mark_email_read_outlined),
            label: const Text('Send verification code'),
          ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppPalette.accentLight,
            ),
          ),
        ],
      ],
    );
  }
}

class _ChangePassword extends ConsumerStatefulWidget {
  const _ChangePassword();
  @override
  ConsumerState<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends ConsumerState<_ChangePassword> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _open = false, _busy = false, _hidden = true;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ended = await container
          .read(accountSecurityRepositoryProvider)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
      container.invalidate(signedInDevicesProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ended == 0
                ? 'Password changed.'
                : 'Password changed. $ended other ${ended == 1 ? 'device was' : 'devices were'} signed out.',
          ),
        ),
      );
      if (!mounted) return;
      _current.clear();
      _next.clear();
      _confirm.clear();
      setState(() => _open = false);
    } on AccountSecurityFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_open) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: () => setState(() => _open = true),
          icon: const Icon(Icons.lock_reset),
          label: const Text('Change password'),
        ),
      );
    }
    InputDecoration field(String label, {String? helper}) => InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 2,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show passwords' : 'Hide passwords',
        onPressed: () => setState(() => _hidden = !_hidden),
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off),
      ),
    );
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const ValueKey('current-password'),
            controller: _current,
            obscureText: _hidden,
            autofillHints: const [AutofillHints.password],
            decoration: field('Current password'),
            validator: (value) =>
                (value ?? '').isEmpty ? 'Enter your current password.' : null,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            key: const ValueKey('new-password'),
            controller: _next,
            obscureText: _hidden,
            autofillHints: const [AutofillHints.newPassword],
            decoration: field('New password'),
            validator: ownerPasswordError,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            key: const ValueKey('confirm-password'),
            controller: _confirm,
            obscureText: _hidden,
            decoration: field('Confirm new password'),
            validator: (value) =>
                value != _next.text ? 'Passwords must match.' : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Other devices will be signed out. This phone stays signed in.',
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppPalette.accentLight,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Save new password'),
          ),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _open = false),
            child: const Text('Keep current password'),
          ),
        ],
      ),
    );
  }
}

class _Devices extends ConsumerWidget {
  const _Devices();

  Future<void> _signOutOthers(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign out other devices?',
      message: 'They will need your password to sign in again.',
      keepLabel: 'Keep signed in',
      confirmLabel: 'Sign out others',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ended = await container
          .read(accountSecurityRepositoryProvider)
          .signOutOthers();
      container.invalidate(signedInDevicesProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '$ended other ${ended == 1 ? 'device' : 'devices'} signed out.',
          ),
        ),
      );
    } on AccountSecurityFailure catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dates = MaterialLocalizations.of(context);
    final state = ref.watch(signedInDevicesProvider);
    final rows = state.asData?.value;
    if (rows == null) {
      return state.hasError
          ? Text(
              state.error is AccountSecurityFailure
                  ? (state.error! as AccountSecurityFailure).message
                  : 'Devices could not be loaded.',
            )
          : const LinearProgressIndicator(minHeight: 2);
    }
    final others = rows.where((row) => !row.current).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SeparatedRows(
          indent: 40,
          children: [
            for (final row in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  row.clientType == 'web'
                      ? Icons.computer_outlined
                      : Icons.phone_android,
                ),
                title: Text(
                  row.current
                      ? 'This phone'
                      : row.clientType == 'web'
                      ? 'Browser'
                      : 'Phone',
                ),
                subtitle: Text(
                  'Last used ${dates.formatMediumDate(row.lastUsedAt)} · '
                  '${TimeOfDay.fromDateTime(row.lastUsedAt).format(context)}',
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (others > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppPalette.accentLight,
              ),
              onPressed: () => _signOutOthers(context, ref),
              icon: const Icon(Icons.logout),
              label: Text(
                'Sign out $others other ${others == 1 ? 'device' : 'devices'}',
              ),
            ),
          )
        else
          Text(
            'Only this phone is signed in.',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

/// Shows the verified phone, and adds or changes it with an SMS code.
class _PhoneNumber extends ConsumerStatefulWidget {
  const _PhoneNumber({required this.phone});
  final String? phone;
  @override
  ConsumerState<_PhoneNumber> createState() => _PhoneNumberState();
}

class _PhoneNumberState extends ConsumerState<_PhoneNumber> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _code = TextEditingController();
  bool _editing = false, _sent = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function(AccountSecurityRepository) action,
  ) async {
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(container.read(accountSecurityRepositoryProvider));
    } on AccountSecurityFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    await _run((repository) async {
      await repository.requestPhoneCode(indianMobileDigits(_number.text)!);
      if (mounted) setState(() => _sent = true);
    });
  }

  Future<void> _confirm() => _run((repository) async {
    await repository.confirmPhone(
      indianMobileDigits(_number.text)!,
      _code.text.trim(),
    );
    if (!mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Phone number verified. You can sign in with it.'),
      ),
    );
    setState(() {
      _editing = false;
      _sent = false;
      _code.clear();
    });
    await container.read(sessionControllerProvider.notifier).refreshSession();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.phone != null) ...[
            Text(widget.phone!, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.sm),
            const Row(
              children: [
                Icon(Icons.verified_outlined, size: 18),
                SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text('Verified · sign in with a code sent to it'),
                ),
              ],
            ),
          ] else
            Text(
              'Add your mobile number to sign in with a code instead of a password.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppPalette.amber,
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _editing = true),
              icon: const Icon(Icons.phone_outlined),
              label: Text(
                widget.phone == null ? 'Add phone number' : 'Change number',
              ),
            ),
          ),
        ],
      );
    }
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const ValueKey('account-phone'),
            controller: _number,
            enabled: !_busy && !_sent,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()-]')),
              LengthLimitingTextInputFormatter(16),
            ],
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              prefixText: '+91 ',
            ),
            validator: validateIndianMobile,
          ),
          if (_sent) ...[
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const ValueKey('account-phone-code'),
              controller: _code,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(8),
              ],
              decoration: const InputDecoration(labelText: 'Code from the SMS'),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _editing = false;
                        _sent = false;
                        _error = null;
                      }),
                child: const Text('Cancel'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _busy ? null : (_sent ? _confirm : _send),
                child: Text(_sent ? 'Verify number' : 'Send code'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Checks the whole push chain: this phone, the server and Firebase.
class _TestNotification extends ConsumerStatefulWidget {
  const _TestNotification();
  @override
  ConsumerState<_TestNotification> createState() => _TestNotificationState();
}

class _TestNotificationState extends ConsumerState<_TestNotification> {
  bool _busy = false;

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      final result = await ref.read(pushRegistrarProvider).sendTest();
      message = result.sent > 0
          ? 'Sent. It should appear in a few seconds.'
          : result.phones == 0
          ? 'This phone is not set up for notifications. Allow notifications '
                'for MuscleDesk in your phone settings, then try again.'
          : 'Firebase did not accept the notification'
                '${result.codes.isEmpty ? '' : ' (${result.codes.join(', ')})'}. '
                'Try again later.';
    } on DioException catch (error) {
      final data = error.response?.data;
      final code = data is Map && data['error'] is Map
          ? data['error']['code']
          : null;
      message = code == 'PUSH_UNAVAILABLE'
          ? 'Notifications are not set up on the server yet.'
          : 'The test could not be sent. Try again later.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(pushPlatformProvider) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          available
              ? 'Membership, dues and join request alerts come to this phone.'
              : 'Notifications are available in the Android app.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (available) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('send-test-notification'),
              onPressed: _busy ? null : _send,
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Send test notification'),
            ),
          ),
        ],
      ],
    );
  }
}
