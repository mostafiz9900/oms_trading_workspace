/// Shared timeout settings for automatic logout (background pause, idle).
class SessionTimeoutConfig {
  static const Duration backgroundLogoutTimeout = Duration(minutes: 5);

  /// Logout after this long in the foreground without a touch (OWASP L-5).
  static const Duration foregroundIdleTimeout = Duration(minutes: 15);
  static const String backgroundedAtStorageKey = 'session_backgrounded_at';
}
