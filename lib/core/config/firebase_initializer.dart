import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../firebase_options.dart';
import '../utils/emulator_stub.dart'
    if (dart.library.js_interop) '../utils/emulator_web.dart';
import 'app_config.dart';

class FirebaseInitializer {
  static Future<void> initialize() async {
    if (AppConfig.useFirebaseEmulator) {
      await prepareAuthEmulator(AppConfig.emulatorHost);
    }
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (AppConfig.useFirebaseEmulator) {
      FirebaseFirestore.instance.useFirestoreEmulator(
        AppConfig.emulatorHost,
        8080,
      );
      await FirebaseStorage.instance.useStorageEmulator(
        AppConfig.emulatorHost,
        9199,
      );
      FirebaseFunctions.instanceFor(
        region: AppConfig.functionsRegion,
      ).useFunctionsEmulator(AppConfig.emulatorHost, 5001);
      if (!kIsWeb) {
        await FirebaseAuth.instance.useAuthEmulator(
          AppConfig.emulatorHost,
          9099,
        );
      }
    }
  }
}
