import 'dart:js_interop';
import '../../firebase_options.dart';

@JS('prepareLocalAuth')
external JSPromise<JSAny?> _prepare(JSString host, JSObject options);

Future<void> prepareAuthEmulator(String host) async {
  await _prepare(
    host.toJS,
    DefaultFirebaseOptions.currentPlatform.asMap.jsify() as JSObject,
  ).toDart;
}
