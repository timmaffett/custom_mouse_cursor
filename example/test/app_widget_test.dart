import 'package:custom_mouse_cursor/custom_mouse_cursor.dart';
import 'package:custom_mouse_cursor_example/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows every cursor sample', (WidgetTester tester) async {
    // The host running the tests has no cursor plugin, so answer for it.
    // Windows uses the engine's own channel instead of the plugin's.
    Future<Object?> answer(MethodCall call) async =>
        call.method.startsWith('createCustomCursor')
        ? (call.arguments as Map<Object?, Object?>)['name']
        : null;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('custom_mouse_cursor'),
      answer,
    );
    messenger.setMockMethodCallHandler(SystemChannels.mouseCursor, answer);

    // The hook recurses when a test changes the view's metrics.
    CustomMouseCursor.noOnMetricsChangedHook = true;

    // Wide, because the test font is much wider than real ones.
    tester.view.physicalSize = const Size(2600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Decoding images needs real asynchronous work.
    await tester.runAsync(initializeCursors);
    await tester.pumpWidget(const MyApp());

    expect(find.byType(CursorTesterSelectorRegion), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });
}
