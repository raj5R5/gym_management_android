import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/app/app.dart';
import 'package:gym_management_app/core/config/app_config.dart';
import 'package:gym_management_app/core/network/api_client.dart';
import 'package:gym_management_app/features/auth/data/auth_api_service.dart';
import 'package:gym_management_app/features/auth/providers/auth_providers.dart';
import 'package:gym_management_app/features/owner_profile/owner_signup_photo.dart';

import 'auth_fakes.dart';

Future<ProviderContainer> pumpGym(
  WidgetTester tester, {
  AuthApiService? api,
  Dio? client,
  FakeCredentialStorage? storage,
  AppConfig? config,
  OwnerSignupPhotoStore? signupPhotos,
}) async {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config ?? AppConfig.fromValues()),
      if (client != null) apiClientProvider.overrideWithValue(client),
      if (signupPhotos != null)
        ownerSignupPhotoStoreProvider.overrideWithValue(signupPhotos),
      authApiServiceProvider.overrideWithValue(api ?? FakeAuthApi()),
      credentialStorageProvider.overrideWithValue(
        storage ?? FakeCredentialStorage(),
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const GymApp(animateDecorations: false),
    ),
  );
  await tester.pump();
  return container;
}

Future<void> enterLogin(
  WidgetTester tester, {
  String? email,
  String? password,
}) async {
  await tester.enterText(
    find.byType(TextFormField).at(0),
    email ?? 'person@example.invalid',
  );
  await tester.enterText(
    find.byType(TextFormField).at(1),
    password ?? syntheticCredential(),
  );
}
