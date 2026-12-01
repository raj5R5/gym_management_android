import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../app/router/app_routes.dart';

/// What the app needs from the phone's push system. Tests use a fake;
/// on Android the real one is Firebase Cloud Messaging.
abstract interface class PushPlatform {
  /// Sets up pushes; [onOpen] gets the screen a tapped notification points at.
  Future<void> start({required void Function(String route) onOpen});
  Future<bool> requestPermission();
  Future<String?> token();
  Stream<String> get tokenRefresh;
}

/// Only screens inside the app; anything else in a push is ignored.
String? safeRoute(Object? route) =>
    route is String && RegExp(r'^/home(/[a-z0-9-]+)*$').hasMatch(route)
    ? route
    : null;

String? pushRoute(Map<String, dynamic> data) {
  if (data['type'] == 'announcement') {
    final gymId = data['gymId'];
    if (gymId is! String || !RegExp(r'^[a-z0-9-]+$').hasMatch(gymId)) {
      return null;
    }
    return AppRoutes.memberAnnouncementsFor(gymId);
  }
  return safeRoute(data['route']);
}

class FirebasePushPlatform implements PushPlatform {
  static const _channel = AndroidNotificationChannel(
    'muscledesk_alerts',
    'Gym alerts',
    description: 'Memberships, dues, join requests and payments.',
    importance: Importance.high,
  );
  final _local = FlutterLocalNotificationsPlugin();
  var _started = false;

  @override
  Future<void> start({required void Function(String route) onOpen}) async {
    if (_started) return;
    _started = true;
    await Firebase.initializeApp();
    void open(Object? route) {
      final target = safeRoute(route);
      if (target != null) onOpen(target);
    }

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked once, through Firebase (requestPermission).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) => open(response.payload),
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      open(launch?.notificationResponse?.payload);
    }
    // While the app is open, iOS shows the push itself when asked to;
    // Android does not, so it gets a local notification instead.
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
    FirebaseMessaging.onMessage.listen((message) {
      if (!Platform.isAndroid) return;
      final notification = message.notification;
      if (notification == null) return;
      _local.show(
        id: message.hashCode & 0x7fffffff,
        title: notification.title,
        body: notification.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: pushRoute(message.data),
      );
    });
    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => open(pushRoute(message.data)),
    );
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) open(pushRoute(initial.data));
  }

  @override
  Future<bool> requestPermission() async {
    final settings = await FirebaseMessaging.instance.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Registers with Firebase; the answer is this app's installation ID,
  /// which the server sends pushes to.
  @override
  Future<String?> token() async {
    final messaging = FirebaseMessaging.instance;
    final id = messaging.onRegistered.first.timeout(
      const Duration(seconds: 20),
    );
    await messaging.register();
    return id;
  }

  @override
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onRegistered;
}
