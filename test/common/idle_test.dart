import 'dart:convert';

import 'package:fl_clash/common/idle.dart';
import 'package:fl_clash/core/api/core_api.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('idle settings are opt-in and survive a profile restart', () {
    final defaults = AppSettingProps.fromJson({});
    expect(defaults.idleMonitor, isFalse);
    expect(defaults.idleSeconds, 1200);
    final custom = defaults.copyWith(idleMonitor: true, idleSeconds: 3723);
    final restored = AppSettingProps.fromJson(jsonDecode(jsonEncode(custom)));
    expect(restored.idleSeconds, 3723);
    expect(restored.idleMonitor, isTrue);
  });

  test('idle duration covers every preset and both boundaries', () {
    for (final seconds in [1, 3723, ...idlePresets]) {
      expect(parseIdleDuration(idleDuration(seconds)), seconds);
    }
    for (final invalid in [
      '00:00:00',
      '24:00:01',
      '25:00:00',
      '1:60:00',
      '00:00:60',
      '',
      null,
    ]) {
      expect(parseIdleDuration(invalid), isNull);
    }
  });

  test('pause once, then ask only after fresh user input', () {
    final monitor = IdleMonitor();
    IdleAction? tick(int stamp, int ms, {bool paused = false}) => monitor
        .sample(stamp: stamp, milliseconds: ms, limit: 60, paused: paused);
    expect(tick(1, 59999), isNull);
    expect(tick(1, 60000), IdleAction.pause);
    expect(tick(1, 60001), isNull);
    monitor.pausedAt(1);
    expect(tick(1, 10, paused: true), isNull);
    expect(tick(2, 5000, paused: true), isNull);
    expect(tick(3, 10, paused: true), IdleAction.ask);
    expect(tick(4, 10, paused: true), isNull);
    expect(tick(4, 60000), IdleAction.pause);
    monitor.pausedAt(4);
    monitor.reset();
    expect(tick(5, 10, paused: true), isNull);
    expect(tick(6, -1), isNull);
    expect(tick(7, 0x80000000), isNull);
  });

  test('idle control does not overwrite a normal config patch', () {
    expect(const ConfigPatch().toJson(), isEmpty);
    for (final paused in [true, false]) {
      expect(ConfigPatch(idlePaused: paused).toJson(), {'idlePaused': paused});
    }
  });
}
