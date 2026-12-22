import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/config/firebase_initializer.dart';

export 'app/app.dart' show DGRLApp;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await FirebaseInitializer.initialize();
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'Firebase unavailable. Check configuration and restart.',
            ),
          ),
        ),
      ),
    );
    return;
  }

  runApp(const ProviderScope(child: DGRLApp()));
}
