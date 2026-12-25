import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/config/idle.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('Windows idle controls edit settings at narrow widths', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TestApp(
        locale: Locale('en'),
        wrapInProviderScope: true,
        child: Center(
          child: SizedBox(
            width: 320,
            child: Column(
              children: [IdleMonitorItem(), IdleLimitItem(), IdleCustomItem()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(IdleLimitItem)),
      listen: false,
    );
    expect(container.read(appSettingProvider).idleSeconds, 1200);
    await tester.tap(find.text('Pause when idle'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).idleMonitor, isTrue);
    await tester.tap(find.byTooltip('+ 1 seconds'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).idleSeconds, 1201);
    expect(find.text('00:20:01'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
