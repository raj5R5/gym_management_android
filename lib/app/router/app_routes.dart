abstract final class AppRoutes {
  static const startup = '/startup';

  /// The first screen when signed out.
  static const welcome = '/welcome';
  static const login = '/login';
  static const signup = '/sign-up';
  static const phonePasswordReset = '/forgot-password';
  static const passwordRecovery = '/recover-access';
  static const activate = '/activate';
  static const privacySupport = '/privacy-support';
  static const accountDeletion = '/account-deletion';
  static const home = '/home';
  static const dashboard = '/home/dashboard';
  static const revenue = '/home/dashboard/revenue';
  static const outstandingDues = '/home/dashboard/dues';
  static const members = '/home/members';
  static const memberImport = '/home/members/import';
  static const trainers = '/home/trainers';
  static const plans = '/home/plans';
  static const more = '/home/more';
  static const ownerProfile = '/home/more/profile';
  static const gymSettings = '/home/more/settings';
  static const accountSecurity = '/home/more/security';
  static const joinRequests = '/home/more/join-requests';
  static const checkIn = '/home/check-in';
  static const expenses = '/home/expenses';
  static const leads = '/home/leads';
  static const branches = '/home/branches';
  static const pt = '/home/pt';
  static const paymentClaims = '/home/payment-claims';
  static const reports = '/home/reports';
  static const notifications = '/home/notifications';
  static const announcements = '/home/announcements';
  static const holidays = '/home/holidays';
  static const memberAnnouncements = '/home/member-announcements';
  static String memberAnnouncementsFor(String gymId) =>
      '$memberAnnouncements/$gymId';
  static const trainerAnnouncements = '/home/trainer-announcements';
  static String trainerAnnouncementsFor(String gymId) =>
      '$trainerAnnouncements/$gymId';
  static const gymQr = '/home/check-in/qr';
  static const todayVisits = '/home/check-in/today';
}
