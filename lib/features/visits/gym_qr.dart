import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin_dashboard/providers/dashboard_providers.dart';
import '../auth/data/auth_failure.dart';
import '../auth/models/auth_models.dart';
import '../auth/providers/auth_providers.dart';

/// The text inside a gym's check-in QR: muscledesk://gym/<code>.
abstract final class GymQrCode {
  static const prefix = 'muscledesk://gym/';

  /// The gym's check-in code when [raw] is a MuscleDesk gym QR, else null.
  static String? codeFrom(String raw) {
    final text = raw.trim();
    if (!text.startsWith(prefix)) return null;
    final code = text.substring(prefix.length);
    return RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(code) ? code : null;
  }
}

class GymQr {
  const GymQr({required this.qr, required this.gymName, this.joinCode});
  final String qr, gymName;
  final String? joinCode;
}

/// A member or trainer's own check-in, as the server recorded it.
class SelfCheckIn {
  const SelfCheckIn({
    required this.gymName,
    required this.role,
    required this.checkedInAt,
    required this.nextCheckInAt,
  });
  final String gymName;
  final DateTime checkedInAt, nextCheckInAt;
  final AuthRole role;
}

class GymQrFailure implements Exception {
  const GymQrFailure(this.message, {this.nextCheckInAt});
  final String message;

  /// Set when the member checked in within the last 6 hours.
  final DateTime? nextCheckInAt;
  @override
  String toString() => 'GymQrFailure: $message';
}

class GymQrRepository {
  GymQrRepository(this._client);
  final Dio _client;

  Future<Map<String, dynamic>> _call(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final body = (await call()).data;
      if (body is! Map<String, dynamic> ||
          body['success'] != true ||
          body['data'] is! Map<String, dynamic>) {
        throw const GymQrFailure('Unexpected response.');
      }
      return body['data'] as Map<String, dynamic>;
    } on DioException catch (error) {
      final data = error.response?.data;
      final failure = data is Map ? data['error'] : null;
      final code = failure is Map ? failure['code'] : null;
      final details = failure is Map ? failure['details'] : null;
      final next = details is Map
          ? DateTime.tryParse('${details['nextCheckInAt']}')?.toLocal()
          : null;
      throw GymQrFailure(switch (code) {
        'GYM_CLOSED_TODAY' =>
          details is Map && details['title'] is String
              ? 'The gym is closed today (${details['title']}).'
              : 'The gym is closed today.',
        'CHECK_IN_TOO_SOON' => 'You checked in recently.',
        'GYM_QR_NOT_RECOGNISED' =>
          'This isn’t your gym’s current QR. Ask the front desk for the new one.',
        'NOT_A_MEMBER_HERE' => 'You are not an active member of this gym.',
        'MEMBERSHIP_NOT_ACTIVE' => switch (details is Map
            ? details['membershipState']
            : null) {
          'frozen' =>
            'Your membership is frozen${details is Map && details['frozenUntil'] is String ? ' until ${details['frozenUntil']}' : ''}. Ask the front desk to unfreeze it.',
          'upcoming' =>
            'Your membership hasn’t started yet. You can check in from its start date.',
          _ =>
            'Your membership is not active. Renew at the front desk to check in.',
        },
        _ => AuthFailure.fromDio(error).message,
      }, nextCheckInAt: next);
    } on TypeError {
      throw const GymQrFailure('The server returned unexpected data.');
    }
  }

  GymQr _qr(Map<String, dynamic> data) => GymQr(
    qr: data['qr'] as String,
    gymName: data['gymName'] as String,
    joinCode: data['joinCode'] as String?,
  );

  /// The owner's gym QR (made on first use).
  Future<GymQr> gymQr(String gymId) async =>
      _qr(await _call(() => _client.get<dynamic>('gyms/$gymId/check-in-qr')));

  /// A new QR: printed copies of the old one stop working.
  Future<GymQr> resetGymQr(String gymId) async => _qr(
    await _call(
      () => _client.post<dynamic>(
        'gyms/$gymId/check-in-qr/reset',
        data: <String, Object>{},
      ),
    ),
  );

  /// The signed-in user scanned [code] at the gym.
  Future<SelfCheckIn> checkIn(String code) async {
    final data = await _call(
      () => _client.post<dynamic>('me/check-in', data: {'code': code}),
    );
    try {
      final visit = data['visit'] as Map;
      return SelfCheckIn(
        gymName: data['gymName'] as String,
        // Earlier member check-in responses omitted the role.
        role: switch (data['role']) {
          'trainer' => AuthRole.trainer,
          'member' || null => AuthRole.member,
          _ => throw const FormatException('Unexpected check-in role.'),
        },
        checkedInAt: DateTime.parse(visit['checkedInAt'] as String).toLocal(),
        nextCheckInAt: DateTime.parse(
          data['nextCheckInAt'] as String,
        ).toLocal(),
      );
    } on TypeError {
      throw const GymQrFailure('The server returned unexpected data.');
    } on FormatException {
      throw const GymQrFailure('The server returned unexpected data.');
    }
  }

  /// Someone not in the gym scanned its QR: the gym and its join code.
  Future<GymQr> lookupForJoining(String code) async {
    final data = await _call(
      () => _client.get<dynamic>(
        'join-requests/qr',
        queryParameters: {'code': code},
      ),
    );
    return GymQr(
      qr: '${GymQrCode.prefix}$code',
      gymName: data['gymName'] as String,
      joinCode: data['joinCode'] as String?,
    );
  }
}

final gymQrRepositoryProvider = Provider<GymQrRepository>(
  (ref) => GymQrRepository(ref.watch(authenticatedApiClientProvider)),
);

final ownerGymQrProvider = FutureProvider.autoDispose<GymQr?>((ref) async {
  final gym = ref.watch(adminGymProvider);
  if (gym == null) return null;
  return ref.watch(gymQrRepositoryProvider).gymQr(gym.gymId);
}, retry: (_, _) => null);
