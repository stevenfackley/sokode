import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sokode_app/import/share_link_inbox.dart';
import 'package:sokode_app/screens/app_bootstrap.dart';
import 'package:sokode_app/store/level_repository.dart';
import 'package:sokode_core/sokode_core.dart';

Level _solvable() => Level(
  width: 5,
  height: 4,
  tiles: [
    ...List.filled(5, Tile.wall),
    Tile.wall,
    Tile.floor,
    Tile.floor,
    Tile.floor,
    Tile.target,
    ...List.filled(5, Tile.wall),
    ...List.filled(5, Tile.wall),
  ],
  playerIndex: 6,
  crateIndexes: const [7],
);

/// What the web engine sends when the URL fragment changes in a running tab
/// under the hash URL strategy: `#<code>` becomes the route `<code>`.
Future<void> _pushRoute(WidgetTester tester, String location) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {
          'location': location,
          'state': null,
        }),
      ),
      (_) {},
    );

/// Registers [inbox] the way main() does: before the app, so it sees pushed
/// routes before MaterialApp.
ShareLinkInbox _register(WidgetTester tester) {
  final inbox = ShareLinkInbox();
  tester.binding.addObserver(inbox);
  addTearDown(() => tester.binding.removeObserver(inbox));
  return inbox;
}

void main() {
  final code = encode(_solvable(), const [Direction.right, Direction.right]);

  test('a pushed route name is a code; the home route is not', () {
    expect(shareCodeFromRoute(Uri.parse(code)), code);
    expect(shareCodeFromRoute(Uri.parse('/$code')), code);
    expect(shareCodeFromRoute(Uri.parse('/')), isNull);
    expect(shareCodeFromRoute(Uri.parse('')), isNull);
  });

  testWidgets('without the inbox, MaterialApp cannot handle the pushed code', (
    tester,
  ) async {
    // The reason the inbox exists: the app has no named routes.
    final repo = MemoryLevelRepository();
    await repo.setFlag(onboardingSeenFlag);
    await tester.pumpWidget(MaterialApp(home: AppBootstrap(repository: repo)));
    await tester.pumpAndSettle();
    await _pushRoute(tester, code);
    await tester.pump();
    expect(tester.takeException(), isNotNull);
  });

  testWidgets('a link opened in a running app imports into the library', (
    tester,
  ) async {
    final inbox = _register(tester);
    final repo = MemoryLevelRepository();
    await repo.setFlag(onboardingSeenFlag);
    await tester.pumpWidget(
      MaterialApp(
        home: AppBootstrap(repository: repo, shareLinks: inbox),
      ),
    );
    await tester.pumpAndSettle();
    await _pushRoute(tester, code);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((await repo.loadCodes()).single.kind, 'imported');
  });

  testWidgets('a link that arrives during the walkthrough imports after it', (
    tester,
  ) async {
    final inbox = _register(tester);
    final repo = MemoryLevelRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: AppBootstrap(repository: repo, shareLinks: inbox),
      ),
    );
    await tester.pumpAndSettle();
    await _pushRoute(tester, code);
    await tester.pumpAndSettle();
    expect(await repo.loadCodes(), isEmpty, reason: 'still onboarding');
    await tester.tap(find.byKey(const ValueKey('onboarding-done')));
    await tester.pumpAndSettle();
    expect((await repo.loadCodes()).single.kind, 'imported');
  });

  testWidgets('a pushed garbage name is refused through the import gate', (
    tester,
  ) async {
    final inbox = _register(tester);
    final repo = MemoryLevelRepository();
    await repo.setFlag(onboardingSeenFlag);
    await tester.pumpWidget(
      MaterialApp(
        home: AppBootstrap(repository: repo, shareLinks: inbox),
      ),
    );
    await tester.pumpAndSettle();
    await _pushRoute(tester, 'not-a-real-code');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('import-error')), findsOneWidget);
    expect(await repo.loadCodes(), isEmpty);
  });
}
