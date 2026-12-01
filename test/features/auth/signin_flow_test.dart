import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/router/app_router.dart';
import 'package:gym_management_app/app/router/app_routes.dart';
import 'package:gym_management_app/core/config/app_config.dart';
import 'package:gym_management_app/features/auth/data/auth_api_service.dart';
import 'package:gym_management_app/features/auth/data/phone_auth_repository.dart';
import 'package:gym_management_app/features/auth/models/auth_models.dart';
import 'package:gym_management_app/features/auth/models/session_state.dart';
import 'package:gym_management_app/features/auth/providers/session_controller.dart';
import 'package:gym_management_app/features/member_app/member_home_page.dart';
import 'package:gym_management_app/features/owner_profile/owner_signup_photo.dart';
import 'package:gym_management_app/features/personal_training/trainer_home_page.dart';
import 'package:image_picker/image_picker.dart';

import '../members/photo_test_support.dart';
import 'auth_fakes.dart';
import 'auth_widget_harness.dart';

Finder field(String key) => find.byKey(ValueKey(key));
Finder primary(String label) => find.widgetWithText(FilledButton, label);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, Finder finder, String value) async {
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
}

Dio clientFor(CallbackAdapter adapter) {
  final client = Dio(
    BaseOptions(baseUrl: 'https://api.example.invalid/api/v1/'),
  )..httpClientAdapter = adapter;
  addTearDown(() => client.close(force: true));
  return client;
}

Map<String, dynamic> phoneSession(AuthTokens tokens, {String? role}) => {
  ...tokenJson(tokens),
  'user': {
    'id': 'phone-test-account',
    'status': 'active',
    'displayName': 'Alex River',
    'phone': '+919876543210',
    'phoneVerified': true,
    'hasPassword': true,
  },
  'gymAccess': [
    if (role != null)
      {
        'id': 'grant',
        'gymId': 'gym-test',
        'gymName': 'Iron Den',
        'status': 'active',
        'role': role,
      },
  ],
};

Future<void> signupToCode(WidgetTester tester, String role) async {
  await tap(tester, find.widgetWithText(OutlinedButton, 'Sign up'));
  await tap(tester, field('role-$role'));
  await enter(tester, field('your-name'), ' Alex River ');
  await enter(tester, field('phone-number'), '+91 98765 43210');
  await tap(tester, primary('Send code'));
}

Future<void> fillPassword(WidgetTester tester, String password) async {
  await enter(tester, field('new-password'), password);
  await enter(tester, field('confirm-password'), password);
}

class _UnavailablePhotoHandoff extends OwnerSignupPhotoStore {
  ({String userId, String gymId})? confirmedFor;
  final String _operation = syntheticCredential();

  @override
  Future<({Uint8List bytes, String operationKey})?> select(
    AppConfig config,
    ImageSource source,
  ) async => (bytes: photoBytes, operationKey: _operation);

  @override
  Future<bool> confirmRegistration({
    required String operationKey,
    required String userId,
    required String gymId,
  }) async {
    expect(operationKey == _operation, isTrue);
    confirmedFor = (userId: userId, gymId: gymId);
    return false;
  }
}

void main() {
  testWidgets('welcome only offers log in, sign up and privacy support', (
    tester,
  ) async {
    await pumpGym(tester);
    await tester.pumpAndSettle();
    expect(find.text('MuscleDesk'), findsOneWidget);
    expect(primary('Log in'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Sign up'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.text('Privacy & support'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
  });

  for (final (input, key, normalized) in [
    (' +91 98765 43210 ', 'phone', '9876543210'),
    (' person@example.invalid ', 'email', 'person@example.invalid'),
  ]) {
    testWidgets('login sends only the $key and preserves the password', (
      tester,
    ) async {
      final tokens = syntheticTokens();
      final password = ' ${syntheticCredential()} ';
      final adapter = CallbackAdapter((request) {
        expect(request.uri.path, '/api/v1/auth/login');
        expect(request.method, 'POST');
        final body = request.data as Map;
        expect(body.keys.toSet(), {key, 'password', 'client'});
        expect(body[key], normalized);
        expect(body['password'] == password, isTrue);
        expect(body['client'], 'mobile');
        return jsonResponse(success({...identityJson(), ...tokenJson(tokens)}));
      });
      final storage = FakeCredentialStorage();
      await pumpGym(
        tester,
        api: DioAuthApiService(clientFor(adapter)),
        storage: storage,
      );
      await tester.pumpAndSettle();
      await tap(tester, primary('Log in'));
      await enterLogin(tester, email: input, password: password);
      await tap(tester, primary('Log in'));
      expect(adapter.requests, hasLength(1));
      expect(storage.value == tokens.refreshToken, isTrue);
      expect(find.text('You are signed in.'), findsOneWidget);
    });
  }

  testWidgets('existing numbers get login and reset links without a session', (
    tester,
  ) async {
    final adapter = CallbackAdapter(
      (request) => jsonResponse(
        success(
          request.path == 'auth/otp/request'
              ? {'resendAfterSeconds': 60}
              : {'status': 'account_exists'},
        ),
      ),
    );
    final storage = FakeCredentialStorage();
    await pumpGym(tester, client: clientFor(adapter), storage: storage);
    await tester.pumpAndSettle();
    await signupToCode(tester, 'member');
    expect(find.text('Sent by SMS to +91 9876543210'), findsOneWidget);
    expect(tester.widget<TextButton>(field('resend-code')).onPressed, isNull);
    await enter(tester, field('otp-code'), '246810');
    await tap(tester, primary('Verify'));
    expect(
      find.text(
        'This number already has an account. Log in or reset your password.',
      ),
      findsOneWidget,
    );
    expect(storage.writes, 0);
    expect(adapter.requests.map((request) => request.path), [
      'auth/otp/request',
      'auth/otp/verify',
    ]);
    await tap(tester, primary('Log in'));
    expect(find.text('Phone number or email'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(OutlinedButton, 'Forgot password'));
    expect(find.text('Use email instead'), findsOneWidget);
  });

  for (final (role, grant, photoFails) in [
    ('owner', 'admin', false),
    ('owner', 'admin', true),
    ('member', null, false),
    ('trainer', 'trainer', false),
    ('member', 'member', false),
  ]) {
    testWidgets(
      '${grant ?? 'unlinked member'} signs up with one verification${photoFails ? ' despite photo handoff failure' : ''}',
      (tester) async {
        final tokens = syntheticTokens();
        final ticket = syntheticCredential();
        const password = ' ';
        final adapter = CallbackAdapter((request) {
          final body = request.data as Map;
          switch (request.path) {
            case 'auth/otp/request':
              expect(body, {'phone': '9876543210'});
              return jsonResponse(success({'resendAfterSeconds': 60}));
            case 'auth/otp/verify':
              expect(body.keys.toSet(), {'phone', 'code'});
              expect(body['phone'], '9876543210');
              expect(body['code'] == '246810', isTrue);
              return jsonResponse(
                success({
                  'status': 'new_account',
                  'phone': '+919876543210',
                  'signupToken': ticket,
                }),
              );
            case 'auth/phone/register-owner':
              expect(role, 'owner');
              expect(body.keys.toSet(), {
                'signupToken',
                'ownerFullName',
                'gymName',
                'password',
                'client',
              });
              expect(body['ownerFullName'], 'Alex River');
              expect(body['gymName'], 'Iron Den');
            case 'auth/phone/register-account':
              expect(role, isNot('owner'));
              expect(body.keys.toSet(), {
                'signupToken',
                'displayName',
                'password',
                'client',
              });
              expect(body['displayName'], 'Alex River');
            default:
              fail('Unexpected route ${request.path}');
          }
          expect(body['signupToken'] == ticket, isTrue);
          expect(body['password'] == password, isTrue);
          expect(body['client'], 'mobile');
          return jsonResponse(success(phoneSession(tokens, role: grant)));
        });
        final storage = FakeCredentialStorage();
        final signupPhotos = photoFails ? _UnavailablePhotoHandoff() : null;
        final container = await pumpGym(
          tester,
          client: clientFor(adapter),
          storage: storage,
          signupPhotos: signupPhotos,
        );
        await tester.pumpAndSettle();
        await signupToCode(tester, role);
        await enter(tester, field('otp-code'), '246810');
        await tap(tester, primary('Verify'));
        expect(find.text('Set a password'), findsOneWidget);
        expect(storage.writes, 0);

        // Returning to the verification step does not consume another code.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('+91 9876543210 is verified.'), findsOneWidget);
        await tap(tester, primary('Continue'));
        await enter(tester, field('new-password'), password);
        await enter(tester, field('confirm-password'), 'mismatch');
        await tap(
          tester,
          primary(role == 'owner' ? 'Continue' : 'Create account'),
        );
        expect(find.text('Passwords must match.'), findsOneWidget);
        expect(adapter.requests, hasLength(2));
        await fillPassword(tester, password);
        if (role == 'owner') {
          await tap(tester, primary('Continue'));
          expect(find.text('Set up your gym'), findsOneWidget);
          await tap(tester, primary('Create my gym'));
          expect(
            find.text('Enter a gym name with 2–120 characters.'),
            findsOneWidget,
          );
          await enter(tester, field('gym-name'), ' Iron Den ');
          await enter(tester, field('owner-email'), 'bad email');
          await tap(tester, primary('Create my gym'));
          expect(find.text('Enter a valid email address.'), findsOneWidget);
          await enter(tester, field('owner-email'), '');
          await tap(tester, primary('Create my gym'));
          expect(
            find.text(
              'Confirm that you are at least 18 to create an owner account.',
            ),
            findsOneWidget,
          );
          expect(adapter.requests, hasLength(2));
          await tap(tester, field('adultAccountConfirmation'));
          if (photoFails) await tap(tester, find.text('Gallery'));
          await tap(tester, primary('Create my gym'));
        } else {
          await tap(tester, primary('Create account'));
        }
        expect(adapter.requests, hasLength(3));
        expect(storage.value == tokens.refreshToken, isTrue);
        expect(
          container.read(sessionControllerProvider),
          isA<SessionAuthenticated>(),
        );
        expect(
          container.read(appRouterProvider).state.uri.path,
          role == 'owner' ? AppRoutes.dashboard : AppRoutes.home,
        );
        expect(
          find.text('Join your gym'),
          grant == null ? findsOneWidget : findsNothing,
        );
        if (grant == 'trainer') {
          expect(find.byType(TrainerHomePage), findsOneWidget);
        }
        if (grant == 'member') {
          expect(find.byType(MemberHomePage), findsOneWidget);
        }
        if (signupPhotos != null) {
          expect(signupPhotos.confirmedFor, (
            userId: 'phone-test-account',
            gymId: 'gym-test',
          ));
          expect(
            find.text(
              'Account created. Add your optional photo from Edit owner profile.',
            ),
            findsOneWidget,
          );
        }
      },
    );
  }

  testWidgets(
    'signup validates details and keeps the number after a bad code',
    (tester) async {
      final adapter = CallbackAdapter((request) {
        if (request.path == 'auth/otp/request') {
          return jsonResponse(success({'resendAfterSeconds': 0}));
        }
        return jsonResponse(failureBody('INVALID_OTP'), status: 400);
      });
      await pumpGym(tester, client: clientFor(adapter));
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(OutlinedButton, 'Sign up'));
      await tap(tester, field('role-trainer'));
      await tap(tester, primary('Send code'));
      expect(
        find.text('Enter your full name (1–120 characters).'),
        findsOneWidget,
      );
      expect(find.text('Enter a 10-digit mobile number.'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      await enter(tester, field('your-name'), 'Alex River');
      await enter(tester, field('phone-number'), '9876543210');
      await tap(tester, primary('Send code'));
      await tap(tester, field('resend-code'));
      expect(
        adapter.requests.where((request) => request.path == 'auth/otp/request'),
        hasLength(2),
      );
      await enter(tester, field('otp-code'), '123456');
      await tap(tester, primary('Verify'));
      expect(
        find.text('That code is not correct or has expired.'),
        findsOneWidget,
      );
      expect(find.text('Sent by SMS to +91 9876543210'), findsOneWidget);
    },
  );

  testWidgets(
    'forgot password confirms code and password together, then logs in',
    (tester) async {
      final tokens = syntheticTokens();
      final password = syntheticCredential();
      final adapter = CallbackAdapter((request) {
        final body = request.data as Map;
        switch (request.path) {
          case 'auth/password-reset/phone/request':
            expect(body, {'phone': '9876543210'});
            return jsonResponse(success({'sent': true}));
          case 'auth/password-reset/phone/confirm':
            expect(body.keys.toSet(), {'phone', 'code', 'password', 'client'});
            expect(body['phone'], '9876543210');
            expect(body['password'] == password, isTrue);
            expect(body['client'], 'mobile');
            if (body['code'] != '246810') {
              return jsonResponse(failureBody('INVALID_OTP'), status: 400);
            }
            return jsonResponse(
              success({...identityJson(), ...tokenJson(tokens)}),
            );
          default:
            fail('Unexpected route ${request.path}');
        }
      });
      final storage = FakeCredentialStorage();
      final container = await pumpGym(
        tester,
        client: clientFor(adapter),
        storage: storage,
      );
      await tester.pumpAndSettle();
      await tap(tester, primary('Log in'));
      await tap(tester, find.text('Forgot password?'));
      await tap(tester, find.text('Use email instead'));
      expect(find.text('Registered email'), findsOneWidget);
      await tap(tester, find.byTooltip('Back to login'));
      await enter(tester, field('phone-number'), '9876543210');
      await tap(tester, primary('Send code'));
      expect(
        find.textContaining('If +91 9876543210 has a verified account'),
        findsOneWidget,
      );
      await enter(tester, field('otp-code'), '111111');
      await tap(tester, primary('Continue'));
      expect(find.text('Set a new password'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await fillPassword(tester, password);
      await tap(tester, primary('Reset password and log in'));
      expect(
        find.text('That code is not correct or has expired.'),
        findsOneWidget,
      );
      expect(storage.writes, 0);
      await enter(tester, field('otp-code'), '246810');
      await tap(tester, primary('Continue'));
      await tap(tester, primary('Reset password and log in'));
      expect(storage.value == tokens.refreshToken, isTrue);
      expect(find.text('You are signed in.'), findsOneWidget);
      expect(container.read(appRouterProvider).state.uri.path, AppRoutes.home);
    },
  );

  testWidgets(
    'signup password fields scroll above a keyboard with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 520);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 210);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final adapter = CallbackAdapter(
        (request) => jsonResponse(
          success(
            request.path == 'auth/otp/request'
                ? {'resendAfterSeconds': 60}
                : {
                    'status': 'new_account',
                    'signupToken': syntheticCredential(),
                    'phone': '+919876543210',
                  },
          ),
        ),
      );
      await pumpGym(tester, client: clientFor(adapter));
      await tester.pumpAndSettle();
      await signupToCode(tester, 'owner');
      await enter(tester, field('otp-code'), '246810');
      await tap(tester, primary('Verify'));
      await fillPassword(tester, '1');
      await tap(tester, primary('Continue'));
      expect(find.text('Set up your gym'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'old OTP login responses are rejected even if they include tokens',
    () async {
      final adapter = CallbackAdapter(
        (_) => jsonResponse(
          success({
            'status': 'signed_in',
            ...identityJson(),
            ...tokenJson(syntheticTokens()),
          }),
        ),
      );
      final repository = PhoneAuthRepository(clientFor(adapter));
      await expectLater(
        repository.verifySignupCode('9876543210', '246810'),
        throwsA(isA<PhoneAuthFailure>()),
      );
    },
  );

  test('accounts created without email or password still deserialize', () {
    final user = AuthUser.fromJson({
      'id': 'u1',
      'email': null,
      'status': 'active',
      'phone': '+919876543210',
      'phoneVerified': true,
      'hasPassword': false,
    });
    expect(user.email, isNull);
    expect(user.contact, '+919876543210');
    expect(user.hasPassword, isFalse);
    expect(
      AuthUser.fromJson({
        'id': 'u1',
        'email': 'a@b.co',
        'status': 'active',
      }).hasPassword,
      isTrue,
    );
  });
}
