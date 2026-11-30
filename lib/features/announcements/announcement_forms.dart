import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/design_tokens.dart';
import '../../shared/widgets/confirm_dialog.dart';
import '../admin_dashboard/models/dashboard_models.dart';
import '../admin_dashboard/providers/dashboard_providers.dart';
import 'announcement_models.dart';
import 'announcements.dart';

class AnnouncementForm extends StatefulWidget {
  const AnnouncementForm({super.key, required this.gym});
  final AdminGymContext gym;

  @override
  State<AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends State<AnnouncementForm> {
  String title = '', body = '';
  var audience = AnnouncementAudience.everyone;
  bool scheduled = false;
  DateTime? date;
  TimeOfDay? time;

  Future<bool> _submit(WidgetRef ref) async {
    DateTime? sendAt;
    if (scheduled) {
      final day = date, clock = time;
      if (day == null || clock == null) {
        throw const AnnouncementFailure('Choose a date and time.');
      }
      sendAt = DateTime(day.year, day.month, day.day, clock.hour, clock.minute);
      final now = DateTime.now();
      if (!sendAt.isAfter(now) ||
          sendAt.isAfter(now.add(const Duration(days: 60)))) {
        throw const AnnouncementFailure(
          'Choose a future time within the next 60 days.',
        );
      }
    }
    await ref
        .read(announcementsRepositoryProvider)
        .createAnnouncement(
          widget.gym.gymId,
          title: title,
          body: body,
          audience: audience,
          sendAt: sendAt,
        );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return _OwnerForm(
      gym: widget.gym,
      title: 'New announcement',
      submitLabel: scheduled ? 'Schedule announcement' : 'Send announcement',
      submit: _submit,
      children: [
        _TitleField(onChanged: (value) => title = value),
        TextFormField(
          decoration: const InputDecoration(labelText: 'Message'),
          maxLength: 1000,
          minLines: 3,
          maxLines: 6,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Enter a message.' : null,
          onChanged: (value) => body = value,
        ),
        Text('Audience', style: Theme.of(context).textTheme.titleSmall),
        RadioGroup<AnnouncementAudience>(
          groupValue: audience,
          onChanged: (value) {
            if (value != null) setState(() => audience = value);
          },
          child: Column(
            children: [
              for (final option in AnnouncementAudience.values)
                RadioListTile(value: option, title: Text(option.label)),
            ],
          ),
        ),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Send now')),
            ButtonSegment(value: true, label: Text('Schedule')),
          ],
          selected: {scheduled},
          onSelectionChanged: (value) =>
              setState(() => scheduled = value.single),
        ),
        if (scheduled) ...[
          Text(
            'Schedule in your phone’s time zone.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(
              date == null ? 'Choose date' : words.formatMediumDate(date!),
            ),
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                firstDate: now,
                lastDate: now.add(const Duration(days: 60)),
                initialDate: date == null || date!.isBefore(now) ? now : date,
              );
              if (picked != null && mounted) setState(() => date = picked);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text(time == null ? 'Choose time' : time!.format(context)),
            onPressed: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: time ?? TimeOfDay.now(),
              );
              if (picked != null && mounted) setState(() => time = picked);
            },
          ),
        ],
      ],
    );
  }
}

class HolidayForm extends StatefulWidget {
  const HolidayForm({super.key, required this.gym, required this.today});
  final AdminGymContext gym;
  final DateTime today;

  @override
  State<HolidayForm> createState() => _HolidayFormState();
}

class _HolidayFormState extends State<HolidayForm> {
  String title = '';
  DateTimeRange? range;
  bool extendPlans = false, announce = true;

  Future<bool> _submit(WidgetRef ref) async {
    final picked = range;
    if (picked == null) {
      throw const AnnouncementFailure('Choose the closed dates.');
    }
    final start = CalendarDate.fromPicker(picked.start).value;
    final end = CalendarDate.fromPicker(picked.end).value;
    final days = end.difference(start).inDays + 1;
    if (days > 31) {
      throw const AnnouncementFailure(
        'Choose at most 31 days, including both dates.',
      );
    }
    if (extendPlans) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Extend active plans?',
        message:
            "Active plans will end $days ${days == 1 ? 'day' : 'days'} later. This can't be undone.",
        confirmLabel: 'Extend plans',
        keepLabel: 'Keep editing',
      );
      if (!confirmed || !mounted || ref.read(adminGymProvider) != widget.gym) {
        return false;
      }
    }
    await ref
        .read(announcementsRepositoryProvider)
        .createHoliday(
          widget.gym.gymId,
          title: title,
          startDate: start,
          endDate: end,
          extendPlans: extendPlans,
          announce: announce,
        );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return _OwnerForm(
      gym: widget.gym,
      title: 'Add holiday',
      submitLabel: 'Save holiday',
      submit: _submit,
      children: [
        _TitleField(onChanged: (value) => title = value),
        OutlinedButton.icon(
          icon: const Icon(Icons.date_range),
          label: Text(
            range == null
                ? 'Choose closed dates'
                : '${words.formatShortDate(range!.start)} – ${words.formatShortDate(range!.end)}',
          ),
          onPressed: () async {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: widget.today,
              currentDate: widget.today,
              lastDate: DateTime(9999, 12, 31),
              initialDateRange: range,
            );
            if (picked != null && mounted) setState(() => range = picked);
          },
        ),
        SwitchListTile(
          title: const Text("Add these days to members' plans"),
          subtitle: const Text(
            'Extend each active plan by the closed days it overlaps.',
          ),
          value: extendPlans,
          onChanged: (value) => setState(() => extendPlans = value),
        ),
        SwitchListTile(
          title: const Text('Tell members and trainers'),
          value: announce,
          onChanged: (value) => setState(() => announce = value),
        ),
      ],
    );
  }
}

class _TitleField extends StatelessWidget {
  const _TitleField({required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextFormField(
    decoration: const InputDecoration(labelText: 'Title'),
    maxLength: 80,
    validator: (value) =>
        (value ?? '').trim().isEmpty ? 'Enter a title.' : null,
    onChanged: onChanged,
  );
}

class _OwnerForm extends ConsumerStatefulWidget {
  const _OwnerForm({
    required this.gym,
    required this.title,
    required this.submitLabel,
    required this.submit,
    required this.children,
  });
  final AdminGymContext gym;
  final String title, submitLabel;
  final Future<bool> Function(WidgetRef) submit;
  final List<Widget> children;

  @override
  ConsumerState<_OwnerForm> createState() => _OwnerFormState();
}

class _OwnerFormState extends ConsumerState<_OwnerForm> {
  final _key = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_busy ||
        !_key.currentState!.validate() ||
        ref.read(adminGymProvider) != widget.gym) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await widget.submit(ref) && mounted) Navigator.pop(context, true);
    } on AnnouncementFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...widget.children.map(
                  (child) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: AbsorbPointer(absorbing: _busy, child: child),
                  ),
                ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: _busy || ref.watch(adminGymProvider) != widget.gym
                      ? null
                      : _save,
                  child: Text(widget.submitLabel),
                ),
                if (_busy && ModalRoute.isCurrentOf(context) == true)
                  const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
