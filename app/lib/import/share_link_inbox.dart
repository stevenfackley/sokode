import 'package:flutter/widgets.dart';

/// Share codes that arrive while the app is already running.
///
/// On web, opening `<page>/#<code>` in a tab that already has Sokode loaded
/// is a same-document fragment change: no reload, so `main()` never sees the
/// code. Flutter's hash URL strategy reports it as a pushed route named
/// `<code>`, and [MaterialApp] would `pushNamed` it. The app has no named
/// routes, so that throws.
///
/// Registered as a [WidgetsBindingObserver] *before* `runApp`, this sees the
/// pushed route before [WidgetsApp] does, claims every name other than `/`
/// as a code, and queues it. The library screen drains the queue through
/// the same gated import as a pasted code, so a garbage name is refused
/// there, never saved.
class ShareLinkInbox extends ChangeNotifier with WidgetsBindingObserver {
  final List<String> _pending = [];

  /// Queues [code] for import.
  void add(String code) {
    _pending.add(code);
    notifyListeners();
  }

  /// Returns and clears everything queued so far.
  List<String> takeAll() {
    final codes = List.of(_pending);
    _pending.clear();
    return codes;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    final code = shareCodeFromRoute(routeInformation.uri);
    if (code == null) return Future.value(false);
    add(code);
    return Future.value(true);
  }
}

/// The share code a pushed route carries, or null for the home route.
///
/// The hash strategy turns `#<code>` into the route `<code>`; a `#/<code>`
/// typed by hand arrives as `/<code>`. Either way the code is the path with
/// any leading slashes removed.
String? shareCodeFromRoute(Uri route) {
  final code = route.path.replaceFirst(RegExp('^/+'), '');
  return code.isEmpty ? null : code;
}
