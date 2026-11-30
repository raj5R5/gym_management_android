import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/core/push/push_platform.dart';
import 'package:gym_management_app/core/push/push_registrar.dart';

import '../../features/auth/auth_fakes.dart';

class _Platform implements PushPlatform {
  bool allowed = true;
  String? id = 'installation-id-0001-abcdefghij';
  final refresh = StreamController<String>.broadcast();
  @override
  Future<void> start({required void Function(String route) onOpen}) async {}
  @override
  Future<bool> requestPermission() async => allowed;
  @override
  Future<String?> token() async => id;
  @override
  Stream<String> get tokenRefresh => refresh.stream;
}

void main() {
  late List<RequestOptions> requests;
  late Dio client;
  setUp(() {
    requests = [];
    client = Dio(BaseOptions(baseUrl: 'https://api.example.invalid/api/v1/'))
      ..httpClientAdapter = CallbackAdapter((options) {
        requests.add(options);
        return jsonResponse(success({'registered': true}));
      });
  });
  Map<String, dynamic> body(int index) =>
      jsonDecode(jsonEncode(requests[index].data)) as Map<String, dynamic>;

  test('only screens inside the app can be opened from a push', () {
    expect(safeRoute('/home/notifications'), '/home/notifications');
    expect(safeRoute('/home/more/join-requests'), '/home/more/join-requests');
    expect(safeRoute('/home'), '/home');
    for (final bad in [
      'https://evil.example',
      '/login',
      '/home/../x',
      '',
      null,
      42,
      '/home/x?y=1',
    ]) {
      expect(safeRoute(bad), isNull, reason: '$bad');
    }
  });

  test('signing in registers this phone; a new ID registers again', () async {
    final platform = _Platform();
    final registrar = PushRegistrar(platform, client);
    await registrar.register();
    expect(requests.single.path, 'account/push-devices');
    expect(body(0), {'token': platform.id, 'platform': 'android'});
    platform.refresh.add('installation-id-0002-abcdefghij');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(body(1)['token'], 'installation-id-0002-abcdefghij');
  });

  test(
    'signing out removes the phone; nothing is sent when nothing was registered',
    () async {
      final platform = _Platform();
      final registrar = PushRegistrar(platform, client);
      await registrar.unregister();
      expect(requests, isEmpty);
      await registrar.register();
      await registrar.unregister();
      expect(requests.last.path, 'account/push-devices/remove');
      expect(body(1), {'token': platform.id});
      await registrar.unregister();
      expect(requests, hasLength(2), reason: 'removed once');
    },
  );

  test(
    'a refused permission, no ID, no push setup or a server error never throws',
    () async {
      final refused = _Platform()..allowed = false;
      await PushRegistrar(refused, client).register();
      final noId = _Platform()..id = null;
      await PushRegistrar(noId, client).register();
      await PushRegistrar(null, client).register();
      expect(requests, isEmpty);
      final failing = Dio()
        ..httpClientAdapter = CallbackAdapter(
          (_) =>
              jsonResponse(failureBody('INTERNAL_SERVER_ERROR'), status: 500),
        );
      await PushRegistrar(_Platform(), failing).register();
    },
  );

  test(
    'a test push registers this phone first and reports where it went',
    () async {
      final paths = <String>[];
      final testClient = Dio()
        ..httpClientAdapter = CallbackAdapter((options) {
          paths.add(options.path);
          return jsonResponse(
            success(
              options.path.endsWith('/test')
                  ? {'sent': 1, 'phones': 1, 'failed': 0, 'codes': <String>[]}
                  : {'registered': true},
            ),
          );
        });
      expect((await PushRegistrar(null, testClient).sendTest()).phones, 0);
      expect(paths, isEmpty);
      final result = await PushRegistrar(_Platform(), testClient).sendTest();
      expect(result.sent, 1);
      expect(result.phones, 1);
      expect(paths, ['account/push-devices', 'account/push-devices/test']);
    },
  );
}
