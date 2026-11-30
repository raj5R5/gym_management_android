import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/design_tokens.dart';
import '../../shared/widgets/page_section.dart';
import '../auth/models/auth_models.dart';
import '../member_app/member_home.dart';
import '../trainers/providers/trainer_providers.dart';
import 'gym_qr.dart';
import 'qr_scan_page.dart';

/// Check in by scanning the QR at the front desk; once every 6 hours.
class GymCheckInCard extends ConsumerStatefulWidget {
  const GymCheckInCard({
    super.key,
    required this.lastCheckInAt,
    required this.nextCheckInAt,
    required this.visitedToday,
    this.top = AppSpacing.xxxl,
  });
  final DateTime? lastCheckInAt, nextCheckInAt;
  final bool visitedToday;
  final double top;
  @override
  ConsumerState<GymCheckInCard> createState() => _GymCheckInCardState();
}

class _GymCheckInCardState extends ConsumerState<GymCheckInCard> {
  bool _busy = false;

  static String _time(DateTime at, MaterialLocalizations words) {
    final now = DateTime.now();
    final time = words.formatTimeOfDay(TimeOfDay.fromDateTime(at));
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay ? time : '$time, ${words.formatShortMonthDay(at)}';
  }

  Future<void> _scan() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    // Read now: the card may scroll away and be disposed while the scan sends.
    final words = MaterialLocalizations.of(context);
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const Scaffold(
          body: QrScanPage(prompt: 'Point the camera at the gym’s QR code'),
        ),
      ),
    );
    if (raw == null || !mounted) return;
    final code = GymQrCode.codeFrom(raw);
    if (code == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'That isn’t a gym check-in QR. Scan the one at the front desk.',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final done = await container.read(gymQrRepositoryProvider).checkIn(code);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Checked in at ${done.gymName} at ${_time(done.checkedInAt, words)}. Have a good session!',
          ),
        ),
      );
      if (done.role == AuthRole.trainer) {
        container.invalidate(trainerHomeProvider);
      } else {
        container.invalidate(memberHomeProvider);
      }
    } on GymQrFailure catch (failure) {
      final next = failure.nextCheckInAt;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            next == null
                ? failure.message
                : '${failure.message} You can check in again after ${_time(next, words)}.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final last = widget.lastCheckInAt;
    final next = widget.nextCheckInAt;
    final waiting = next != null && next.isAfter(DateTime.now());
    return PageSection(
      title: 'Check in',
      top: widget.top,
      trailing: widget.visitedToday
          ? const Chip(
              avatar: Icon(Icons.check, size: 16),
              label: Text('In today'),
            )
          : null,
      children: [
        Text(
          waiting && last != null
              ? 'Checked in at ${_time(last, words)}. You can check in again after ${_time(next, words)}.'
              : 'At the gym? Scan the QR at the front desk to check in.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          key: const ValueKey('scan-gym-qr'),
          onPressed: _busy ? null : _scan,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(_busy ? 'Checking in…' : 'Scan gym QR'),
        ),
      ],
    );
  }
}
