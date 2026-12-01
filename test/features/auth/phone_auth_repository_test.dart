import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_management_app/core/config/app_config.dart';
import 'package:gym_management_app/core/network/api_client.dart';
import 'package:gym_management_app/features/auth/data/phone_auth_repository.dart';

import 'auth_fakes.dart';

void main() {
  late Dio client;
  late PhoneAuthRepository repository;
  late String password;
  late String ticket;

  Future<void> registerOwner() => repository.registerOwner(
    signupToken: ticket,
    ownerFullName: ' Alex River ',
    email: ' owner@example.invalid ',
    password: password,
    gymName: ' Example Gym ',
  );

  setUp(() {
    client = createApiClient(
      AppConfig.fromValues(apiBaseUrl: 'https://api.example.invalid/api/v1/'),
    );
    repository = PhoneAuthRepository(client);
    password = ' ${syntheticCredential()} ';
    ticket = syntheticCredential();
  });
  tearDown(() => client.close(force: true));

  test(
    'owner registration sends only public phone registration fields',
    () async {
      client.options.headers.addAll({
        'Authorization': 'private-header',
        'Cookie': 'private-cookie',
        'Origin': 'https://stale.invalid',
      });
      final tokens = syntheticTokens();
      client.httpClientAdapter = CallbackAdapter((request) {
        expect(request.uri.path, '/api/v1/auth/phone/register-owner');
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], isNull);
        expect(request.headers['Cookie'], isNull);
        expect(request.headers['Origin'], isNull);
        expect(request.followRedirects, isFalse);
        expect(request.extra['authRequired'], isFalse);
        final body = request.data as Map;
        expect(body.keys.toSet(), {
          'signupToken',
          'ownerFullName',
          'email',
          'password',
          'gymName',
          'client',
        });
        expect(body['ownerFullName'], 'Alex River');
        expect(body['email'], 'owner@example.invalid');
        expect(body['gymName'], 'Example Gym');
        expect(body['password'] == password, isTrue);
        expect(body['signupToken'] == ticket, isTrue);
        return jsonResponse(
          success({...identityJson(), ...tokenJson(tokens)}),
          status: 201,
        );
      });
      await registerOwner();
    },
  );

  for (final (status, code, message) in [
    (409, 'DUPLICATE_EMAIL', 'This email is used by another account.'),
    (409, 'DUPLICATE_GYM_NAME', 'A gym with this name already exists.'),
    (400, 'VALIDATION_ERROR', 'Check the details'),
    (429, 'RATE_LIMITED', 'Too many requests.'),
    (503, 'OWNER_REGISTRATION_STORAGE_UNAVAILABLE', 'temporarily unavailable'),
    (500, 'INTERNAL_SERVER_ERROR', 'temporarily unavailable'),
  ]) {
    test('registration maps $code to a safe message', () async {
      client.httpClientAdapter = CallbackAdapter(
        (_) => jsonResponse(failureBody(code), status: status),
      );
      await expectLater(
        registerOwner(),
        throwsA(
          isA<PhoneAuthFailure>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.message, 'message', contains(message))
              .having(
                (e) => e.toString(),
                'safe diagnostics',
                isNot(contains('Test failure')),
              ),
        ),
      );
    });
  }

  test(
    'network failure reports an error and does not repeat registration',
    () async {
      final adapter = CallbackAdapter((request) {
        throw DioException(
          requestOptions: request,
          type: DioExceptionType.receiveTimeout,
        );
      });
      client.httpClientAdapter = adapter;
      await expectLater(
        registerOwner(),
        throwsA(
          isA<PhoneAuthFailure>().having(
            (e) => e.message,
            'message',
            contains('Check your connection'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
    },
  );

  test(
    'unconfigured transport reports configuration without sending',
    () async {
      client.close(force: true);
      client = createApiClient(AppConfig.fromValues());
      repository = PhoneAuthRepository(client);
      await expectLater(
        registerOwner(),
        throwsA(
          isA<PhoneAuthFailure>().having(
            (e) => e.message,
            'message',
            contains('not configured'),
          ),
        ),
      );
    },
  );

  test(
    'missing registration credentials and missing reset acknowledgement fail safely',
    () async {
      client.httpClientAdapter = CallbackAdapter(
        (_) => jsonResponse(success({})),
      );
      await expectLater(registerOwner(), throwsA(isA<PhoneAuthFailure>()));
      await expectLater(
        repository.requestPasswordReset('9876543210'),
        throwsA(isA<PhoneAuthFailure>()),
      );
    },
  );

  test('Indian mobile normalization matches the phone routes', () {
    for (final typed in [
      '9876543210',
      '+91 98765 43210',
      '098765-43210',
      '919876543210',
    ]) {
      expect(indianMobileDigits(typed), '9876543210', reason: typed);
    }
    for (final typed in [
      '12345',
      '5876543210',
      '+1 415 555 0100',
      '98765+43210+',
      '',
    ]) {
      expect(indianMobileDigits(typed), isNull, reason: typed);
    }
    expect(validateIndianMobile('98765'), 'Enter a 10-digit mobile number.');
  });

  test('OTP limit failures expose a human-readable wait', () {
    PhoneAuthFailure failure(String code, int wait) => PhoneAuthFailure.fromDio(
      DioException(
        requestOptions: RequestOptions(),
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 429,
          data: {
            'success': false,
            'error': {
              'code': code,
              'details': {'retryAfterSeconds': wait},
            },
          },
        ),
      ),
    );
    expect(
      failure('OTP_RESEND_TOO_SOON', 42).message,
      'Wait 42 seconds before asking for another code.',
    );
    final limited = failure('OTP_LIMIT_REACHED', 1800);
    expect(limited.message, contains('30 minutes'));
    expect(limited.retryAfterSeconds, 1800);
  });
}
