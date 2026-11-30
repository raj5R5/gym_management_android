import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_providers.dart';
import 'push_platform.dart';

/// What a test push did: phones registered, sent, and Firebase's error codes.
class PushTestResult {
  const PushTestResult({
    required this.phones,
    required this.sent,
    this.codes = const [],
  });
  final int phones, sent;
  final List<String> codes;
}

/// Null where pushes are not set up (tests, iPhone until Apple push is added).
final pushPlatformProvider = Provider<PushPlatform?>((ref) => null);

/// Tells the server which phone gets this account's pushes, and forgets it
/// at sign-out. Failures are quiet: pushes are a convenience, never a blocker.
class PushRegistrar {
  PushRegistrar(this._platform, this._client);
  final PushPlatform? _platform;
  final Dio _client;
  String? _registered;
  StreamSubscription<String>? _refresh;

  Future<void> _send(String token) async {
    await _client.post<dynamic>(
      'account/push-devices',
      data: {'token': token, 'platform': 'android'},
    );
    _registered = token;
  }

  /// After sign-in: asks permission once, then registers this phone.
  Future<void> register() async {
    final platform = _platform;
    if (platform == null) return;
    try {
      if (!await platform.requestPermission()) return;
      final token = await platform.token();
      if (token == null) return;
      await _send(token);
      _refresh ??= platform.tokenRefresh.listen((next) {
        _send(next).catchError((Object _) {});
      });
    } on Object catch (error) {
      // Firebase's code and message say why; they hold no IDs or personal data.
      debugPrint(
        'Push registration skipped (${error is FirebaseException ? '${error.code}: ${error.message}' : error.runtimeType}).',
      );
    }
  }

  /// Registers this phone if needed, then asks the server to push a test.
  Future<PushTestResult> sendTest() async {
    if (_platform == null) return const PushTestResult(phones: 0, sent: 0);
    if (_registered == null) await register();
    final response = await _client.post<dynamic>(
      'account/push-devices/test',
      data: <String, Object>{},
    );
    final body = response.data;
    final data = body is Map && body['data'] is Map ? body['data'] as Map : {};
    int count(String key) => data[key] is int ? data[key] as int : 0;
    return PushTestResult(
      phones: count('phones'),
      sent: count('sent'),
      codes: [
        for (final code in (data['codes'] as List?) ?? const [])
          if (code is String) code,
      ],
    );
  }

  /// Before sign-out, while still signed in: this phone stops getting pushes.
  Future<void> unregister() async {
    final token = _registered;
    if (token == null) return;
    _registered = null;
    await _refresh?.cancel();
    _refresh = null;
    try {
      await _client
          .post<dynamic>('account/push-devices/remove', data: {'token': token})
          .timeout(const Duration(seconds: 3));
    } on Object catch (error) {
      debugPrint('Push removal skipped (${error.runtimeType}).');
    }
  }
}

final pushRegistrarProvider = Provider<PushRegistrar>(
  (ref) => PushRegistrar(
    ref.watch(pushPlatformProvider),
    ref.watch(authenticatedApiClientProvider),
  ),
);
