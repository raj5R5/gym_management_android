import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/push/push_registrar.dart';
import '../features/announcements/announcements.dart';
import '../features/auth/data/auth_failure.dart';
import '../features/auth/models/auth_models.dart';
import '../features/auth/models/session_state.dart';
import '../features/auth/providers/session_controller.dart';
import 'router/app_router.dart';
import 'router/app_routes.dart';
import 'theme/app_theme.dart';
import '../shared/widgets/titanium_surface.dart';
import '../shared/widgets/ambient_motion.dart';

class GymApp extends ConsumerStatefulWidget {
  const GymApp({super.key, this.animateDecorations = true});
  final bool animateDecorations;

  @override
  ConsumerState<GymApp> createState() => _GymAppState();
}

class _GymAppState extends ConsumerState<GymApp> {
  String? _pendingAnnouncement;

  void _openPush(String route) {
    if (!mounted) return;
    if (route.startsWith('${AppRoutes.memberAnnouncements}/')) {
      final session = ref.read(sessionControllerProvider);
      if (session is SessionInitial ||
          session is SessionLoading &&
              (session.operation == SessionOperation.restoring ||
                  session.operation == SessionOperation.refreshing)) {
        _pendingAnnouncement = route;
        return;
      }
      final gymId = route.substring(AppRoutes.memberAnnouncements.length + 1);
      if (session is SessionAuthenticated &&
          session.identity.hasActiveGymRole(gymId, AuthRole.trainer)) {
        ref.invalidate(trainerAnnouncementsProvider(gymId));
        route = AppRoutes.trainerAnnouncementsFor(gymId);
      } else {
        ref.invalidate(memberAnnouncementsProvider(gymId));
      }
    }
    ref.read(appRouterProvider).go(route);
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(sessionControllerProvider, (previous, session) {
      if (session is SessionInitial) _restoreSession();
      if (session is SessionAuthenticated && _pendingAnnouncement != null) {
        final route = _pendingAnnouncement!;
        _pendingAnnouncement = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => _openPush(route));
      } else if (session is SessionUnauthenticated ||
          session is SessionLoading &&
              session.operation == SessionOperation.loggingOut) {
        _pendingAnnouncement = null;
      }
      // Signed in (or restored): this phone gets the account's pushes.
      if (session is SessionAuthenticated &&
          previous is! SessionAuthenticated &&
          ref.read(pushPlatformProvider) != null) {
        ref.read(pushRegistrarProvider).register();
      }
    }, fireImmediately: true);
    // A tapped notification opens its screen.
    ref.read(pushPlatformProvider)?.start(onOpen: _openPush).catchError((
      Object error,
    ) {
      debugPrint('Push setup skipped (${error.runtimeType}).');
    });
  }

  Future<void> _restoreSession() async {
    // Defer mutations until the initial widget/provider build has completed.
    await Future<void>.value();
    if (!mounted || ref.read(sessionControllerProvider) is! SessionInitial) {
      return;
    }
    try {
      await ref.read(sessionControllerProvider.notifier).restoreSession();
    } on AuthFailure {
      // Recovery publishes SessionError, preserving credentials when retryable.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'MuscleDesk',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      builder: (context, child) => AmbientMotionSettings(
        enabled: widget.animateDecorations,
        child: TitaniumCanvas(child: child ?? const SizedBox.shrink()),
      ),
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
