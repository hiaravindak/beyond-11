/// Application-wide constants for BEYOND 11.
abstract final class AppConstants {
  static const String appName = 'BEYOND 11';
  static const String teamSubtitle = 'CRICKET CLUB';

  /// Official Super Admin identity.
  static const String superAdminName = 'AK';
  static const int superAdminJerseyNumber = 33;

  /// Asset paths.
  static const String logoAsset = 'assets/images/beyond11_logo.jpg';

  /// Firestore collection names.
  static const String usersCollection = 'users';
  static const String playersCollection = 'players';
  static const String matchesCollection = 'matches';
  static const String inningsCollection = 'innings';
  static const String deliveriesCollection = 'deliveries';
  static const String announcementsCollection = 'announcements';
  static const String profileEditRequestsCollection = 'profile_edit_requests';
  static const String playerStatisticsCollection = 'player_statistics';
  static const String performanceCardsCollection = 'performance_cards';
  static const String notificationsCollection = 'notifications';
  static const String auditLogsCollection = 'audit_logs';
}
