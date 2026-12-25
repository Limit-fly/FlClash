import 'dart:ffi';

import 'package:ffi/ffi.dart';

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
final _wts = DynamicLibrary.open('wtsapi32.dll');
final _query = _wts
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Uint32,
        Int32,
        Pointer<Pointer<Uint32>>,
        Pointer<Uint32>,
      ),
      int Function(int, int, int, Pointer<Pointer<Uint32>>, Pointer<Uint32>)
    >('WTSQuerySessionInformationW');
final _free = _wts
    .lookupFunction<
      Void Function(Pointer<Uint32>),
      void Function(Pointer<Uint32>)
    >('WTSFreeMemory');

bool? _sessionLocked(Arena arena) {
  const currentSession = 0xffffffff;
  const sessionInfoEx = 25;
  final data = arena<Pointer<Uint32>>();
  final length = arena<Uint32>();
  if (_query(0, currentSession, sessionInfoEx, data, length) == 0) return null;
  final info = data.value;
  if (info == nullptr) return null;
  try {
    // WTSINFOEXW: level, alignment padding, session ID, state, flags.
    if (length.value < 20 || info[0] != 1) return null;
    return switch (info[4]) {
      0 => true,
      1 => false,
      _ => null,
    };
  } finally {
    _free(info);
  }
}

typedef IdleReading = ({int stamp, int milliseconds, bool locked});

class WindowsIdleClock {
  int? _lockedStamp;

  IdleReading? read() => using((arena) {
    final locked = _sessionLocked(arena);
    final input = arena<_LastInput>();
    input.ref.size = sizeOf<_LastInput>();
    final stamp = _lastInput(input) != 0 ? input.ref.stamp : null;
    return sample(ticks: _ticks(), stamp: stamp, locked: locked);
  });

  IdleReading? sample({
    required int ticks,
    required int? stamp,
    required bool? locked,
  }) {
    if (locked == true) {
      // Input on the sign-in screen must neither reset the clock nor request a resume.
      _lockedStamp ??= stamp ?? ticks;
    } else if (locked == false) {
      _lockedStamp = null;
    }
    final last = _lockedStamp ?? stamp;
    if (last == null) return null;
    final elapsed = (ticks - last) & 0xffffffff;
    if (elapsed > 0x7fffffff) return null;
    return (stamp: last, milliseconds: elapsed, locked: _lockedStamp != null);
  }
}
