import 'dart:io';
import 'dart:ui' as ui;

import 'package:custom_mouse_cursor/custom_mouse_cursor.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plain square image, [size] pixels wide.
Future<ui.Image> squareImage(int size) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    Paint()..color = const Color(0xFF2196F3),
  );
  return recorder.endRecording().toImage(size, size);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  // Windows uses the engine's own channel and method names.
  final channel = Platform.isWindows
      ? SystemChannels.mouseCursor
      : const MethodChannel('custom_mouse_cursor');
  final suffix = Platform.isWindows ? '/windows' : '';

  // A current limitation: the package always uses 1.0 on macOS, so cursors are
  // blurry on Retina screens.
  final devicePixelRatio = Platform.isMacOS
      ? 1.0
      : ui.PlatformDispatcher.instance.implicitView!.devicePixelRatio;

  final calls = <MethodCall>[];

  Map<Object?, Object?> argumentsOf(MethodCall call) =>
      call.arguments as Map<Object?, Object?>;

  List<MethodCall> callsTo(String method) =>
      calls.where((call) => call.method == '$method$suffix').toList();

  setUp(() {
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'createCustomCursor$suffix'
          ? argumentsOf(call)['name']
          : null;
    });
  });

  tearDown(() {
    CustomMouseCursor.disposeAll();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('image() registers the image with its size and hotspot', () async {
    final cursor = await CustomMouseCursor.image(
      await squareImage(16),
      hotX: 3,
      hotY: 5,
      finalizeForCurrentDPR: false,
    );

    final arguments = argumentsOf(callsTo('createCustomCursor').single);
    expect(arguments['name'], cursor.key);
    expect(arguments['width'], 16);
    expect(arguments['height'], 16);
    expect(arguments['hotX'], 3.0);
    expect(arguments['hotY'], 5.0);
    expect(cursor.isValid, isTrue);
  });

  test('image() scales the image and hotspot to the screen', () async {
    // An image for twice the current ratio always has to be scaled by half.
    final cursor = await CustomMouseCursor.image(
      await squareImage(32),
      hotX: 8,
      hotY: 12,
      thisImagesDevicePixelRatio: devicePixelRatio * 2,
    );

    final arguments = argumentsOf(callsTo('createCustomCursor').last);
    expect(arguments['name'], cursor.key);
    expect(arguments['width'], 16);
    expect(arguments['height'], 16);
    expect(arguments['hotX'], 4.0);
    expect(arguments['hotY'], 6.0);
    expect(cursor.currentCursorDevicePixelRatio, devicePixelRatio);
  });

  test('icon() takes its size and hotspot in logical pixels', () async {
    await CustomMouseCursor.icon(
      const IconData(0x41),
      size: 24,
      hotX: 2,
      hotY: 7,
    );

    final arguments = argumentsOf(callsTo('createCustomCursor').single);
    expect(arguments['width'], (24 * devicePixelRatio).floor());
    expect(arguments['height'], (24 * devicePixelRatio).floor());
    expect(arguments['hotX'], (2 * devicePixelRatio).round());
    expect(arguments['hotY'], (7 * devicePixelRatio).round());
  });

  test('the buffer is BGRA on Windows and PNG elsewhere', () async {
    await CustomMouseCursor.image(
      await squareImage(4),
      finalizeForCurrentDPR: false,
    );

    final buffer =
        argumentsOf(callsTo('createCustomCursor').single)['buffer']
            as Uint8List;
    if (Platform.isWindows) {
      expect(buffer, hasLength(4 * 4 * 4));
      expect(buffer.take(4), [0xF3, 0x96, 0x21, 0xFF]);
    } else {
      expect(buffer.skip(1).take(3), 'PNG'.codeUnits);
    }
  });

  test('dispose() deletes the cursor', () async {
    final cursor = await CustomMouseCursor.image(
      await squareImage(4),
      finalizeForCurrentDPR: false,
    );
    cursor.dispose();

    expect(
      argumentsOf(callsTo('deleteCustomCursor').single)['name'],
      cursor.key,
    );
    expect(cursor.isValid, isFalse);
  });

  test('disposeAll() deletes every cursor', () async {
    final cursors = [
      for (var i = 0; i < 3; i++)
        await CustomMouseCursor.image(
          await squareImage(4),
          finalizeForCurrentDPR: false,
        ),
    ];
    CustomMouseCursor.disposeAll();

    expect(
      callsTo('deleteCustomCursor').map((call) => argumentsOf(call)['name']),
      unorderedEquals(cursors.map((cursor) => cursor.key)),
    );
    expect(cursors.any((cursor) => cursor.isValid), isFalse);
  });

  testWidgets('a MouseRegion activates the cursor', (tester) async {
    final cursor = (await tester.runAsync(
      () async => CustomMouseCursor.image(
        await squareImage(4),
        finalizeForCurrentDPR: false,
      ),
    ))!;
    await tester.pumpWidget(
      MouseRegion(cursor: cursor, child: const SizedBox.expand()),
    );
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await tester.pump();

    expect(argumentsOf(callsTo('setCustomCursor').single)['name'], cursor.key);
  });
}
