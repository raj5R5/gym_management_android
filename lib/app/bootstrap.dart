import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/config/public_app_info.dart';
import '../core/push/push_platform.dart';
import '../core/push/push_registrar.dart';
import 'app.dart';

void bootstrap() {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final publicInfo = PublicAppInfo.fromEnvironment();
  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        publicAppInfoProvider.overrideWithValue(publicInfo),
        // Android only for now: iPhone pushes need Apple push setup first.
        if (Platform.isAndroid)
          pushPlatformProvider.overrideWithValue(FirebasePushPlatform()),
      ],
      child: const GymApp(),
    ),
  );
}
