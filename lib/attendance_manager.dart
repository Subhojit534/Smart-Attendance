class AttendanceManager {
  static bool isLocked = false;
  static DateTime? lockedUntil;
  static bool flowCompleted = false;

  /// Start 1 minute lock after first QR
  static void startLock() {
    isLocked = true;
    lockedUntil = DateTime.now().add(const Duration(minutes: 1));
    Future.delayed(const Duration(minutes: 1), () {
      isLocked = false; // auto release after 1 min
    });
  }

  /// Reset if student cheats or fails
  static void resetFlow() {
    isLocked = false;
    flowCompleted = false;
    lockedUntil = null;
  }
}
