import 'dart:convert';

import 'package:fl_clash/common/idle.dart';
import 'package:fl_clash/common/windows_idle.dart';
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

  test('lock-screen input cannot postpone a pause or open the prompt', () {
    final clock = WindowsIdleClock();
    final monitor = IdleMonitor();
    IdleAction? tick(int now, int? stamp, bool? locked, {bool paused = false}) {
      final reading = clock.sample(ticks: now, stamp: stamp, locked: locked)!;
      return monitor.sample(
        stamp: reading.stamp,
        milliseconds: reading.milliseconds,
        locked: reading.locked,
        limit: 5,
        paused: paused,
      );
    }

    expect(tick(1000, 1000, true), isNull);
    expect(tick(5999, 5900, true), isNull);
    expect(tick(6000, null, true), IdleAction.pause);
    monitor.pausedAt(1000);
    expect(tick(6200, 6200, true, paused: true), isNull);
    expect(tick(6300, 6300, null, paused: true), isNull);
    expect(tick(12000, 1000, false, paused: true), IdleAction.ask);
    expect(tick(12100, 12100, false, paused: true), isNull);
    expect(tick(13000, 13000, true, paused: true), isNull);
    expect(tick(14000, 14000, false, paused: true), isNull);
  });

  test('the locked clock tolerates unavailable input and tick rollover', () {
    final clock = WindowsIdleClock();
    expect(
      clock.sample(ticks: 0xfffffff0, stamp: null, locked: true)?.milliseconds,
      0,
    );
    expect(clock.sample(ticks: 0x20, stamp: 1, locked: true)?.milliseconds, 48);
    expect(
      clock.sample(ticks: 0x30, stamp: 0x28, locked: false)?.milliseconds,
      8,
    );
    expect(clock.sample(ticks: 0x40, stamp: null, locked: false), isNull);
  });

  test('idle control does not overwrite a normal config patch', () {
    expect(const ConfigPatch().toJson(), isEmpty);
    for (final paused in [true, false]) {
      expect(ConfigPatch(idlePaused: paused).toJson(), {'idlePaused': paused});
    }
  });
}
