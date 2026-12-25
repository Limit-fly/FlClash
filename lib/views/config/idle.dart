import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/idle.dart';
import 'package:fl_clash/manager/idle_control.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void _setSeconds(WidgetRef ref, int seconds) {
  ref
      .read(appSettingProvider.notifier)
      .update((value) => value.copyWith(idleSeconds: seconds.clamp(1, 86400)));
}

class IdleMonitorItem extends ConsumerWidget {
  const IdleMonitorItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ConfigToggleItem(
    title: (l) => l.idleMonitor,
    selector: appSettingProvider.select((v) => v.idleMonitor),
    onChanged: (ref, value) => ref
        .read(appSettingProvider.notifier)
        .update((v) => v.copyWith(idleMonitor: value)),
  );
}

class IdleLimitItem extends ConsumerWidget {
  const IdleLimitItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seconds = ref
        .watch(appSettingProvider.select((v) => v.idleSeconds))
        .clamp(1, 86400);
    return ListItem<int>.options(
      title: Text(context.appLocalizations.idleLimit),
      options: [...idlePresets, if (!idlePresets.contains(seconds)) seconds],
      value: seconds,
      textBuilder: idleDuration,
      onChanged: (n) => _setSeconds(ref, n),
    );
  }
}

class IdleCustomItem extends ConsumerWidget {
  const IdleCustomItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final seconds = ref
        .watch(appSettingProvider.select((v) => v.idleSeconds))
        .clamp(1, 86400);
    final value = idleDuration(seconds);
    Widget step(String unit, int delta) => IconButton(
      tooltip: '${delta > 0 ? '+' : '−'} 1 $unit',
      icon: GlyphIcon(delta > 0 ? AppGlyphs.add : AppGlyphs.remove),
      onPressed: seconds + delta < 1 || seconds + delta > 86400
          ? null
          : () => _setSeconds(ref, seconds + delta),
    );
    Widget unit(String label, int amount, int start) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        step(label, amount),
        Text(value.substring(start, start + 2)),
        step(label, -amount),
      ],
    );
    return ListItem.input(
      dialogTitle: l.idleLimit,
      value: value,
      hintText: '00:00:01 – 24:00:00',
      maxLength: 8,
      resetValue: '00:20:00',
      title: Row(
        children: [
          Expanded(child: Text(l.custom)),
          unit(l.hours, 3600, 0),
          const Text(':'),
          unit(l.minutes, 60, 3),
          const Text(':'),
          unit(l.seconds, 1, 6),
        ],
      ),
      validator: (s) =>
          parseIdleDuration(s) == null ? '00:00:01 – 24:00:00' : null,
      onChanged: (s) {
        if (parseIdleDuration(s) case final n?) _setSeconds(ref, n);
      },
    );
  }
}

class IdleControlItem extends ConsumerWidget {
  const IdleControlItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final enabled = ref.watch(appSettingProvider.select((v) => v.idleMonitor));
    final status = ref.watch(idleControlProvider);
    final running = ref.watch(isStartProvider);
    final elapsed = status.seconds;
    final suspended = ref.watch(suspendProvider);
    return ListItem(
      title: Text(
        !running
            ? l.start
            : status.paused
            ? l.idleResume
            : l.idlePause,
      ),
      subtitle: status.paused
          ? Text(l.idlePaused)
          : !enabled || !running || suspended
          ? null
          : Text(
              elapsed == null
                  ? l.idleUnavailable
                  : '${l.idleElapsed}  ${idleDuration(elapsed)}',
            ),
      onTap: status.busy || suspended
          ? null
          : () {
              if (!running) {
                ref.read(commonActionProvider.notifier).toggleRunning();
              } else {
                unawaited(
                  ref.read(idleControlProvider.notifier).change(!status.paused),
                );
              }
            },
    );
  }
}
