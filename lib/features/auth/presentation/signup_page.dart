import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/design_tokens.dart';
import '../../../core/config/app_config.dart';
import '../../account_privacy/privacy_support_page.dart';
import '../../owner_profile/owner_signup_photo.dart';
import '../data/auth_failure.dart';
import '../data/phone_auth_repository.dart';
import '../models/auth_models.dart';
import '../models/owner_registration.dart';
import '../providers/session_controller.dart';
import 'auth_form_widgets.dart';

enum _Role {
  owner(
    'Gym owner',
    'Run your gym, members and money',
    Icons.storefront_outlined,
  ),
  member('Member', 'See your plan and mark attendance', Icons.person_outline),
  trainer('Trainer', 'Your clients and sessions', Icons.sports_gymnastics);

  const _Role(this.label, this.detail, this.icon);
  final String label, detail;
  final IconData icon;
}

enum _Step { role, details, code, accountExists, password, gym }

class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key});

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  static const _photoPreviewSize = 96.0;

  final _detailsForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  final _gymForm = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _gym = TextEditingController();
  final _email = TextEditingController();
  _Step _step = _Step.role;
  _Role _role = _Role.owner;
  PhoneVerification? _verification;
  String? _digits;
  String? _error;
  DateTime? _resendAt;
  bool _busy = false;
  bool _adultConfirmed = false;
  bool _photoBusy = false;
  ({Uint8List bytes, String operationKey})? _photo;
  String? _photoError;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _phone,
      _code,
      _password,
      _confirmation,
      _gym,
      _email,
    ]) {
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
    if (_busy || _photoBusy) return;
    switch (_step) {
      case _Step.role:
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.welcome);
        }
      case _Step.details:
        _go(_Step.role);
      case _Step.code || _Step.accountExists:
        _go(_Step.details);
      case _Step.password:
        _go(_Step.code);
      case _Step.gym:
        _go(_Step.password);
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
      if (failure.code == 'SIGNUP_TICKET_INVALID') {
        _verification = null;
        _code.clear();
        _go(_Step.code, error: failure.message);
      } else if (failure.code == 'PHONE_ALREADY_REGISTERED') {
        _verification = const PhoneAccountExists();
        _password.clear();
        _confirmation.clear();
        _go(_Step.accountExists);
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

  void _submitDetails() {
    if (_busy || !_detailsForm.currentState!.validate()) return;
    final digits = indianMobileDigits(_phone.text)!;
    if (digits == _digits) {
      _go(switch (_verification) {
        PhoneAccountExists() => _Step.accountExists,
        PhoneNewAccount() => _Step.password,
        null => _Step.code,
      });
    } else {
      _sendCode(digits);
    }
  }

  Future<void> _sendCode(String digits) => _run(() async {
    final sent = await ref
        .read(phoneAuthRepositoryProvider)
        .requestSignupCode(digits);
    if (!mounted) return;
    if (digits != _digits) {
      _verification = null;
      _password.clear();
      _confirmation.clear();
      _adultConfirmed = false;
      _photo = null;
      _photoError = null;
    }
    _digits = digits;
    _code.clear();
    _resendAt = DateTime.now().add(sent.resendAfter);
    _go(_Step.code);
  });

  Future<void> _verify() async {
    if (_busy || !_codeForm.currentState!.validate()) return;
    await _run(() async {
      final verification = await ref
          .read(phoneAuthRepositoryProvider)
          .verifySignupCode(_digits!, _code.text);
      if (!mounted) return;
      _verification = verification;
      _code.clear();
      _go(switch (verification) {
        PhoneAccountExists() => _Step.accountExists,
        PhoneNewAccount() => _Step.password,
      });
    });
  }

  void _submitPassword() {
    if (_busy || !_passwordForm.currentState!.validate()) return;
    if (_role == _Role.owner) {
      _go(_Step.gym);
    } else {
      _register();
    }
  }

  void _submitGym() {
    if (_busy || _photoBusy || !_gymForm.currentState!.validate()) return;
    _register();
  }

  Future<void> _choosePhoto(ImageSource source) async {
    if (_busy || _photoBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _photoBusy = true;
      _photo = null;
      _photoError = null;
    });
    try {
      final photo = await ref
          .read(ownerSignupPhotoStoreProvider)
          .select(ref.read(appConfigProvider), source);
      if (mounted) setState(() => _photo = photo);
    } catch (_) {
      if (mounted) {
        setState(() {
          _photoError =
              'Could not choose a photo. Try another source or continue without a photo.';
        });
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    if (_busy || _photoBusy) return;
    setState(() => _photoBusy = true);
    try {
      await ref.read(ownerSignupPhotoStoreProvider).clear();
      if (mounted) {
        setState(() {
          _photo = null;
          _photoError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _photoError = 'Could not remove the photo. Try again.');
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<bool> _confirmPhoto(AuthIdentity identity, String operationKey) async {
    final gym = identity.gymAccess
        .where(
          (access) =>
              access.role == AuthRole.admin &&
              access.status == AccountStatus.active,
        )
        .singleOrNull;
    if (gym == null) return false;
    try {
      return await ref
          .read(ownerSignupPhotoStoreProvider)
          .confirmRegistration(
            operationKey: operationKey,
            userId: identity.user.id,
            gymId: gym.gymId,
          );
    } catch (_) {
      return false;
    }
  }

  Future<void> _register() => _run(() async {
    final repository = ref.read(phoneAuthRepositoryProvider);
    final ticket = (_verification as PhoneNewAccount).signupToken;
    final response = _role == _Role.owner
        ? await repository.registerOwner(
            signupToken: ticket,
            ownerFullName: _name.text,
            gymName: _gym.text,
            email: _email.text,
            password: _password.text,
          )
        : await repository.registerAccount(
            signupToken: ticket,
            displayName: _name.text,
            password: _password.text,
          );
    if (!mounted) return;
    final photo = _role == _Role.owner ? _photo : null;
    final photoSaved =
        photo == null ||
        await _confirmPhoto(response.identity, photo.operationKey);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(sessionControllerProvider.notifier).adoptSignIn(response);
    if (mounted) TextInput.finishAutofillContext();
    if (!photoSaved && messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Account created. Add your optional photo from Edit owner profile.',
          ),
        ),
      );
    }
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_photoBusy && _step == _Step.role,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: AuthFormPage(
        key: ValueKey(_step),
        title: 'Sign up',
        maxWidth: 480,
        backEnabled: !_busy && !_photoBusy,
        onBack: _back,
        children: [
          AuthFormPanel(
            children: switch (_step) {
              _Step.role => _roles(),
              _Step.details => _details(),
              _Step.code => _codeFields(),
              _Step.accountExists => _existingAccount(),
              _Step.password => _passwordFields(),
              _Step.gym => _gymFields(),
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          PrivacySupportLink(enabled: !_busy && !_photoBusy),
        ],
      ),
    ),
  );

  List<Widget> _roles() => [
    Text('Choose your role', style: Theme.of(context).textTheme.headlineSmall),
    for (final role in _Role.values) ...[
      Material(
        type: MaterialType.transparency,
        child: ListTile(
          key: ValueKey('role-${role.name}'),
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          leading: Icon(role.icon),
          title: Text(role.label),
          subtitle: Text(role.detail),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            _role = role;
            _go(_Step.details);
          },
        ),
      ),
      if (role != _Role.values.last) const Divider(height: 1),
    ],
  ];

  List<Widget> _details() => [
    Text(
      'Your name and phone',
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    Form(
      key: _detailsForm,
      child: Column(
        spacing: AppSpacing.md,
        children: [
          TextFormField(
            key: const ValueKey('your-name'),
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Your full name',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: ownerFullNameError,
          ),
          AuthPhoneField(
            controller: _phone,
            enabled: !_busy,
            onSubmit: _submitDetails,
          ),
        ],
      ),
    ),
    if (_error case final error?) AuthErrorText(error),
    ValueListenableBuilder(
      valueListenable: _phone,
      builder: (_, value, _) => AuthSubmitButton(
        label: _digits != null && _digits == indianMobileDigits(value.text)
            ? 'Continue'
            : 'Send code',
        busyLabel: 'Sending…',
        busy: _busy,
        onPressed: _submitDetails,
      ),
    ),
  ];

  List<Widget> _codeFields() => [
    Text('Verify your phone', style: Theme.of(context).textTheme.headlineSmall),
    if (_verification is PhoneNewAccount) ...[
      Text('+91 $_digits is verified.'),
      FilledButton(
        onPressed: () => _go(_Step.password),
        child: const Text('Continue'),
      ),
    ] else ...[
      Text('Sent by SMS to +91 $_digits'),
      AuthCodeForm(
        formKey: _codeForm,
        controller: _code,
        busy: _busy,
        submitLabel: 'Verify',
        busyLabel: 'Checking…',
        onSubmit: _verify,
        resendAt: _resendAt,
        onResend: () => _sendCode(_digits!),
        error: _error,
      ),
    ],
  ];

  List<Widget> _existingAccount() => [
    Semantics(
      liveRegion: true,
      child: Text(
        'This number already has an account. Log in or reset your password.',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
    FilledButton(
      onPressed: () => context.push(AppRoutes.login),
      child: const Text('Log in'),
    ),
    OutlinedButton(
      onPressed: () => context.push(AppRoutes.phonePasswordReset),
      child: const Text('Forgot password'),
    ),
  ];

  List<Widget> _passwordFields() => [
    Text('Set a password', style: Theme.of(context).textTheme.headlineSmall),
    Form(
      key: _passwordForm,
      child: NewPasswordFields(
        password: _password,
        confirmation: _confirmation,
        enabled: !_busy,
        onSubmit: _submitPassword,
      ),
    ),
    if (_error case final error?) AuthErrorText(error),
    AuthSubmitButton(
      label: _role == _Role.owner ? 'Continue' : 'Create account',
      busyLabel: 'Creating account…',
      busy: _busy,
      onPressed: _submitPassword,
    ),
  ];

  List<Widget> _gymFields() => [
    Text('Set up your gym', style: Theme.of(context).textTheme.headlineSmall),
    Form(
      key: _gymForm,
      child: Column(
        spacing: AppSpacing.md,
        children: [
          TextFormField(
            key: const ValueKey('gym-name'),
            controller: _gym,
            enabled: !_busy && !_photoBusy,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Gym name',
              prefixIcon: Icon(Icons.storefront_outlined),
            ),
            validator: ownerGymNameError,
          ),
          TextFormField(
            key: const ValueKey('owner-email'),
            controller: _email,
            enabled: !_busy && !_photoBusy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email (optional)',
              helperText: 'For receipts and account recovery.',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? null : ownerEmailError(value),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submitGym(),
          ),
          FormField<bool>(
            initialValue: _adultConfirmed,
            validator: (value) => value == true
                ? null
                : 'Confirm that you are at least 18 to create an owner account.',
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  key: const ValueKey('adultAccountConfirmation'),
                  contentPadding: EdgeInsets.zero,
                  value: field.value ?? false,
                  onChanged: _busy || _photoBusy
                      ? null
                      : (value) {
                          _adultConfirmed = value ?? false;
                          field.didChange(value);
                        },
                  title: const Text(
                    'I am at least 18 and authorized to manage this gym.',
                  ),
                ),
                if (field.errorText case final error?) AuthErrorText(error),
              ],
            ),
          ),
        ],
      ),
    ),
    Text(
      'Owner photo (optional)',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    if (_photo case final photo?)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.card),
          child: Image.memory(
            photo.bytes,
            width: _photoPreviewSize,
            height: _photoPreviewSize,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.person_outline),
          ),
        ),
      ),
    if (_photoBusy)
      const LinearProgressIndicator(semanticsLabel: 'Preparing photo'),
    Wrap(
      spacing: AppSpacing.sm,
      children: [
        TextButton.icon(
          onPressed: _busy || _photoBusy
              ? null
              : () => _choosePhoto(ImageSource.gallery),
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Gallery'),
        ),
        TextButton.icon(
          onPressed: _busy || _photoBusy
              ? null
              : () => _choosePhoto(ImageSource.camera),
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('Camera'),
        ),
        if (_photo != null)
          TextButton(
            onPressed: _busy || _photoBusy ? null : _removePhoto,
            child: const Text('Remove selection'),
          ),
      ],
    ),
    if (_photoError case final error?) AuthErrorText(error),
    if (_error case final error?) AuthErrorText(error),
    AuthSubmitButton(
      label: 'Create my gym',
      busyLabel: 'Creating gym…',
      busy: _busy,
      onPressed: _photoBusy ? null : _submitGym,
    ),
  ];
}
