import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sokode_app/make/editor_state.dart';
import 'package:sokode_app/make/maker_screen.dart';
import 'package:sokode_app/store/level_repository.dart';
import 'package:sokode_core/sokode_core.dart';

void main() {
  /// Authors the one-push level, test-solves it and opens the publish
  /// dialog. Default 8x8 board: player 9, crate 10, target 11 — one right
  /// push solves it.
  Future<MemoryLevelRepository> publishOnePushLevel(
    WidgetTester tester, {
    Uri? sharePage,
  }) async {
    final repo = MemoryLevelRepository();
    // Inject the editor so the test can author directly (driving every paint
    // gesture through the canvas is editor_state_test's coverage, not this
    // test's).
    final editor = EditorState();
    await tester.pumpWidget(
      MaterialApp(
        home: MakerScreen(
          repository: repo,
          editor: editor,
          sharePage: sharePage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    editor.brush = Brush.player;
    editor.paint(9);
    editor.brush = Brush.crate;
    editor.paint(10);
    editor.brush = Brush.target;
    editor.paint(11);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ElevatedButton>(find.byKey(const ValueKey('publish')))
          .enabled,
      isFalse,
      reason: 'no solve captured yet',
    );

    await tester.tap(find.byKey(const ValueKey('test-play')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ElevatedButton>(find.byKey(const ValueKey('publish')))
          .enabled,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('publish')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-dialog')), findsOneWidget);
    return repo;
  }

  /// Records what the app writes to the system clipboard.
  List<String> captureClipboard(WidgetTester tester) {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          copied.add(args['text']! as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return copied;
  }

  testWidgets(
    'publish is gated on a verified solve and emits an importable code',
    (tester) async {
      final repo = await publishOnePushLevel(tester);

      // The saved code must survive the full import gate.
      final saved = (await repo.loadCodes()).single;
      expect(saved.kind, 'mine');
      expect(
        const LevelImporter(SokobanPlus()).import(saved.code),
        isA<ImportSuccess>(),
      );
    },
  );

  testWidgets('Copy link copies <page>/#<code> when there is a page', (
    tester,
  ) async {
    final copied = captureClipboard(tester);
    final repo = await publishOnePushLevel(
      tester,
      sharePage: Uri.parse('https://sokode.example/'),
    );
    final code = (await repo.loadCodes()).single.code;

    await tester.tap(find.byKey(const ValueKey('copy-link')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('copy-code')));
    await tester.pump();

    expect(copied, ['https://sokode.example/#$code', code]);
  });

  testWidgets('without a page (not web) only the bare code is offered', (
    tester,
  ) async {
    final copied = captureClipboard(tester);
    final repo = await publishOnePushLevel(tester);
    final code = (await repo.loadCodes()).single.code;

    expect(find.byKey(const ValueKey('copy-link')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('copy-code')));
    await tester.pump();

    expect(copied, [code]);
  });
}
