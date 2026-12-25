import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/idle.dart';
import 'package:fl_clash/common/window.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final class _LastInput extends Struct {
  @Uint32()
  external int size;

  @Uint32()
  external int stamp;
}

final _lastInput = DynamicLibrary.open('user32.dll')
    .lookupFunction<
      Int32 Function(Pointer<_LastInput>),
      int Function(Pointer<_LastInput>)
    >('GetLastInputInfo');
final _ticks = DynamicLibrary.open(
  'kernel32.dll',
).lookupFunction<Uint32 Function(), int Function()>('GetTickCount');

({int stamp, int milliseconds})? _sample() => using((arena) {
  final input = arena<_LastInput>();
  input.ref.size = sizeOf<_LastInput>();
  if (_lastInput(input) == 0) return null;
  final stamp = input.ref.stamp;
  final milliseconds = (_ticks() - stamp) & 0xffffffff;
  if (milliseconds > 0x7fffffff) return null;
  return (stamp: stamp, milliseconds: milliseconds);
});

typedef IdleStatus = ({bool paused, bool busy, int? seconds});

final idleControlProvider = NotifierProvider<IdleControl, IdleStatus>(
  IdleControl.new,
);

class IdleControl extends Notifier<IdleStatus> {
  final _monitor = IdleMonitor();
  Timer? _timer;
  int _revision = 0;
  bool _asking = false;

  @override
  IdleStatus build() {
    ref.onDispose(() => _timer?.cancel());
    if (system.isWindows && !ref.read(isDeveloperBuildProvider)) {
      ref.listen(
        appSettingProvider.select((v) => (v.idleMonitor, v.idleSeconds)),
        (_, next) {
          _watch(next.$1);
        },
        fireImmediately: true,
      );
      ref.listen(suspendProvider, (_, value) {
        if (value) _reset();
      });
      ref.listen(isStartProvider, (_, running) {
        if (!running) _reset();
      });
      ref.listen(coreStatusProvider, (_, status) {
        if (status != CoreStatus.connected) _reset();
      });
    }
    return (paused: false, busy: false, seconds: null);
  }

  void _reset() {
    _revision++;
    _monitor.reset();
    state = (paused: false, busy: false, seconds: null);
  }

  void _watch(bool enabled) {
    _timer?.cancel();
    if (!enabled) {
      _monitor.reset();
      return;
    }
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  void _tick() {
    if (_asking || state.busy || !_active) return;
    final input = _sample();
    final seconds = input == null ? null : input.milliseconds ~/ 1000;
    if (seconds != state.seconds) {
      state = (paused: state.paused, busy: false, seconds: seconds);
    }
    if (input == null) return;
    final action = _monitor.sample(
      stamp: input.stamp,
      milliseconds: input.milliseconds,
      limit: ref.read(appSettingProvider).idleSeconds,
      paused: state.paused,
    );
    switch (action) {
      case IdleAction.pause:
        unawaited(change(true, stamp: input.stamp));
      case IdleAction.ask:
        unawaited(globalState.safeRun(_ask));
      case null:
        break;
    }
  }

  bool get _active =>
      ref.read(isStartProvider) &&
      !ref.read(suspendProvider) &&
      ref.read(coreStatusProvider) == CoreStatus.connected;

  Future<void> _ask() async {
    _asking = true;
    final revision = _revision;
    bool current() =>
        ref.mounted &&
        revision == _revision &&
        _active &&
        state.paused &&
        ref.read(appSettingProvider).idleMonitor;
    try {
      await window?.show();
      if (!current()) return;
      final l = currentAppLocalizations;
      final yes = await dialogs.showMessage(
        title: l.idlePaused,
        message: TextSpan(text: l.idleWelcome),
        confirmText: l.idleResume,
        cancelText: l.idleStay,
      );
      if (yes == true && current()) await change(false);
    } finally {
      _asking = false;
    }
  }

  Future<void> change(bool pause, {int? stamp}) async {
    if (!_active || state.busy || state.paused == pause) return;
    final core = ref.read(coreHandlerProvider);
    final session = core.session;
    if (session == null) return;
    final revision = ++_revision;
    state = (paused: state.paused, busy: true, seconds: state.seconds);
    try {
      await globalState.safeRun(() async {
        await core.updateConfig(
          ConfigPatch(idlePaused: pause),
          generation: session.connectionGeneration,
        );
        if (!ref.mounted || revision != _revision) return;
        if (pause &&
            stamp != null &&
            ref.read(appSettingProvider).idleMonitor) {
          _monitor.pausedAt(stamp);
        } else {
          _monitor.reset();
        }
        state = (paused: pause, busy: false, seconds: state.seconds);
      });
    } finally {
      if (ref.mounted && revision == _revision && state.busy) {
        state = (paused: state.paused, busy: false, seconds: state.seconds);
      }
    }
  }
}
