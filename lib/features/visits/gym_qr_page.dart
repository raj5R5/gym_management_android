import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/router/app_routes.dart';
import '../../app/theme/design_tokens.dart';
import '../../shared/sharing/share_pdf.dart';
import '../../shared/widgets/confirm_dialog.dart';
import '../../shared/widgets/page_section.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import 'gym_qr.dart';

/// A printable A4 poster: the gym's name, its QR and how to use it.
Future<Uint8List> gymQrPoster(GymQr qr) {
  final document = pw.Document(title: '${qr.gymName} check-in QR');
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            qr.gymName,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 36, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Scan to check in', style: const pw.TextStyle(fontSize: 22)),
          pw.SizedBox(height: 32),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: qr.qr,
            width: 340,
            height: 340,
          ),
          pw.SizedBox(height: 32),
          pw.Text(
            'Members: open the MuscleDesk app and tap "Scan gym QR".',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 16),
          ),
          if (qr.joinCode != null) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'New here? Sign in to MuscleDesk with your phone and scan this '
              'QR, or enter the gym code ${qr.joinCode}.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 14),
            ),
          ],
        ],
      ),
    ),
  );
  return document.save();
}

/// The QR as a PNG with a white margin, for WhatsApp or a print shop.
Future<Uint8List> gymQrImage(String data) async {
  const size = 1024.0, margin = 96.0;
  final painter = QrPainter(
    data: data,
    version: QrVersions.auto,
    eyeStyle: const QrEyeStyle(color: Colors.black),
    dataModuleStyle: const QrDataModuleStyle(color: Colors.black),
  );
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      const Rect.fromLTWH(0, 0, size, size),
      Paint()..color = Colors.white,
    )
    ..translate(margin, margin);
  painter.paint(canvas, const Size(size - 2 * margin, size - 2 * margin));
  final image = await recorder.endRecording().toImage(
    size.toInt(),
    size.toInt(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// The owner's gym QR: members scan it to check in.
class GymQrPage extends ConsumerStatefulWidget {
  const GymQrPage({super.key});
  @override
  ConsumerState<GymQrPage> createState() => _GymQrPageState();
}

class _GymQrPageState extends ConsumerState<GymQrPage> {
  bool _busy = false;

  /// The QR a reset just returned. Shown at once, so Print and Share can
  /// never use the old QR that stopped working.
  GymQr? _replaced;

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final gym = ref.read(adminGymProvider);
    if (gym == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Make a new QR?',
      message:
          'The QR you printed or shared stops working. Print the new one and '
          'replace it at the front desk.',
      confirmLabel: 'Make new QR',
      keepLabel: 'Keep current QR',
      destructive: true,
    );
    if (!ok || !mounted || ref.read(adminGymProvider) != gym) return;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final repository = container.read(gymQrRepositoryProvider);
    await _run(() async {
      final fresh = await repository.resetGymQr(gym.gymId);
      // The owner may have left the page; the new QR still worked.
      if (!messenger.mounted || container.read(adminGymProvider) != gym) return;
      if (mounted) setState(() => _replaced = fresh);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('New QR ready. Print it to replace the old one.'),
        ),
      );
    }, 'The QR could not be replaced. Try again.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.listen(adminGymProvider, (_, _) => setState(() => _replaced = null));
    final state = ref.watch(ownerGymQrProvider);
    final qr = _replaced ?? (state.isLoading ? null : state.asData?.value);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(AppRoutes.dashboard),
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(child: Text('Gym QR', style: theme.textTheme.titleLarge)),
          ],
        ),
        if (state.hasError && qr == null)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                const Text('The gym QR could not be loaded.'),
                TextButton(
                  onPressed: () => ref.invalidate(ownerGymQrProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          )
        else if (qr == null)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Container(
              // A white quiet zone keeps the code scannable on the dark theme.
              color: Colors.white,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SizedBox.square(
                key: ValueKey('gym-qr:${qr.qr}'),
                dimension: 240,
                child: QrImageView(
                  key: const ValueKey('gym-qr'),
                  data: qr.qr,
                  semanticsLabel: 'Check-in QR for ${qr.gymName}',
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            qr.gymName,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          PageSection(
            title: 'How it works',
            children: [
              const Text(
                'Put this QR at the front desk. Members open MuscleDesk, tap '
                'Scan gym QR, and the visit shows on their calendar. They can '
                'check in again 6 hours later.',
              ),
              if (qr.joinCode != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'People not in your gym yet can scan it to ask to join '
                  '(gym code ${qr.joinCode}).',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.icon(
                key: const ValueKey('print-gym-qr'),
                onPressed: _busy
                    ? null
                    : () => _run(
                        () async => sharePdf(
                          await gymQrPoster(qr),
                          title: '${qr.gymName} check-in QR',
                        ),
                        'The poster could not be made. Try again.',
                      ),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Print poster (PDF)'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('share-gym-qr'),
                onPressed: _busy
                    ? null
                    : () => _run(
                        () async => shareFile(
                          await gymQrImage(qr.qr),
                          fileName: 'gym-check-in-qr.png',
                          mimeType: 'image/png',
                          text:
                              'Scan with MuscleDesk to check in at ${qr.gymName}.',
                        ),
                        'The image could not be shared. Try again.',
                      ),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Share image'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          TextButton.icon(
            key: const ValueKey('reset-gym-qr'),
            onPressed: _busy ? null : _reset,
            icon: const Icon(Icons.refresh),
            label: const Text('Make a new QR'),
          ),
          Text(
            'Use this if a photo of your QR is being shared outside the gym.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
