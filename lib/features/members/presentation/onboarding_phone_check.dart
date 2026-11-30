import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/design_tokens.dart';
import '../../auth/data/phone_auth_repository.dart' show indianMobileDigits;
import '../../gym_join/gym_join.dart';

/// Checks the new member's phone with an SMS code while they are being added:
/// the member reads the code back, and the saved member's phone is verified.
class OnboardingPhoneCheck extends ConsumerStatefulWidget {
  const OnboardingPhoneCheck({
    super.key,
    required this.gymId,
    required this.phone,
    required this.verifiedDigits,
    required this.skipped,
    required this.onVerified,
    required this.onSkip,
    this.error,
  });
  final String gymId, phone;

  /// The 10 digits already verified, if any.
  final String? verifiedDigits;
  final bool skipped;
  final ValueChanged<String> onVerified;
  final ValueChanged<bool> onSkip;

  /// Shown when Continue was tapped before verifying or skipping.
  final String? error;

  @override
  ConsumerState<OnboardingPhoneCheck> createState() =>
      _OnboardingPhoneCheckState();
}

class _OnboardingPhoneCheckState extends ConsumerState<OnboardingPhoneCheck> {
  final _code = TextEditingController();
  String? _sentTo, _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(GymJoinRepository) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(gymJoinRepositoryProvider));
    } on GymJoinFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(String digits) => _run((repository) async {
    await repository.sendNewMemberPhoneCode(widget.gymId, digits);
    if (!mounted) return;
    _code.clear();
    setState(() => _sentTo = digits);
    widget.onSkip(false);
  });

  Future<void> _confirm(String digits) => _run((repository) async {
    await repository.confirmNewMemberPhone(widget.gymId, digits, _code.text);
    if (!mounted) return;
    setState(() => _sentTo = null);
    widget.onVerified(digits);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final digits = indianMobileDigits(widget.phone);
    if (widget.phone.trim().isEmpty) return const SizedBox.shrink();
    if (digits == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Text(
          'Not a 10-digit mobile, so it cannot be verified by SMS.',
          style: theme.textTheme.bodySmall,
        ),
      );
    }
    if (widget.verifiedDigits == digits) {
      return const Padding(
        padding: EdgeInsets.only(bottom: AppSpacing.lg),
        child: Row(
          key: ValueKey('phone-verified'),
          children: [
            Icon(Icons.verified_outlined, size: 18),
            SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('Phone verified')),
          ],
        ),
      );
    }
    final sent = _sentTo == digits;
    final error = _error ?? widget.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.skipped
                ? 'Not verified. You can verify it later from their member page.'
                : sent
                ? 'We texted a code to +91 $digits. Ask the member to read it out.'
                : 'Verify the number: we text the member a code, they read it out.',
            style: theme.textTheme.bodySmall,
          ),
          if (sent) ...[
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const ValueKey('new-member-phone-code'),
              controller: _code,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(8),
              ],
              decoration: const InputDecoration(
                labelText: 'Code from the SMS',
                prefixIcon: Icon(Icons.sms_outlined),
              ),
              onSubmitted: (_) => _confirm(digits),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (sent)
                FilledButton(
                  key: const ValueKey('verify-new-member-phone'),
                  onPressed: _busy ? null : () => _confirm(digits),
                  child: const Text('Verify'),
                ),
              OutlinedButton.icon(
                key: const ValueKey('send-new-member-code'),
                onPressed: _busy ? null : () => _send(digits),
                icon: const Icon(Icons.sms_outlined),
                label: Text(sent ? 'Send again' : 'Send code'),
              ),
              if (!widget.skipped)
                TextButton(
                  key: const ValueKey('skip-phone-check'),
                  onPressed: _busy ? null : () => widget.onSkip(true),
                  child: const Text('Member not here? Skip for now'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
