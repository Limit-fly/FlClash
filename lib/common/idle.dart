const idlePresets = [60, 300, 600, 1200, 1800, 3600, 18000, 43200, 86400];

String idleDuration(int seconds) => [
  seconds ~/ 3600,
  seconds ~/ 60 % 60,
  seconds % 60,
].map((n) => n.toString().padLeft(2, '0')).join(':');

int? parseIdleDuration(String? text) {
  final match = RegExp(
    r'^(\d{1,2}):([0-5]\d):([0-5]\d)$',
  ).firstMatch(text?.trim() ?? '');
  if (match == null) return null;
  final seconds =
      int.parse(match[1]!) * 3600 +
      int.parse(match[2]!) * 60 +
      int.parse(match[3]!);
  return seconds >= 1 && seconds <= 86400 ? seconds : null;
}

enum IdleAction { pause, ask }

class IdleMonitor {
  int? _attempt;
  int? _pending;
  bool _locked = false;

  void reset() {
    _locked = false;
    _attempt = null;
    _pending = null;
  }

  void pausedAt(int stamp) => _pending = stamp;

  IdleAction? sample({
    required int stamp,
    required int milliseconds,
    required int limit,
    required bool paused,
    bool locked = false,
  }) {
    if (milliseconds < 0 || milliseconds > 0x7fffffff) return null;
    final unlocked = _locked && !locked;
    _locked = locked;
    if (paused) {
      if (!locked &&
          _pending != null &&
          (unlocked || (stamp != _pending && milliseconds < 5000))) {
        _pending = null;
        return IdleAction.ask;
      }
      return null;
    }
    _pending = null;
    if (milliseconds < limit.clamp(1, 86400) * 1000 || _attempt == stamp) {
      return null;
    }
    _attempt = stamp;
    return IdleAction.pause;
  }
}
