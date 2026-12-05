import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'screens/app_bootstrap.dart';
import 'store/level_repository.dart';

void main() {
  // Web: sokode.com/#<code> — the URL fragment stays client-side (never in
  // server logs); hand it to the list screen's gated import flow.
  //
  // Read it before runApp, not in a build method: Flutter's hash URL
  // strategy takes the fragment for an initial route name, and once the
  // Navigator reports its first route the address bar is rewritten to "/",
  // after which Uri.base no longer carries the code. e2e/ checks this in a
  // real browser.
  final fragment = kIsWeb && Uri.base.fragment.isNotEmpty
      ? Uri.base.fragment
      : null;
  runApp(SokodeApp(initialImportCode: fragment));
}

class SokodeApp extends StatelessWidget {
  const SokodeApp({super.key, this.initialImportCode});

  /// A share code taken from the launch URL, imported once the library is
  /// on screen.
  final String? initialImportCode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sokode',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: AppBootstrap(
        repository: defaultRepository(),
        initialImportCode: initialImportCode,
      ),
    );
  }
}
