// Firebase options for Roavvy Dev (project roavvy-dev, bundle/package
// com.roavvy.dev). ADR-187 / M227–M228. Same shape as the FlutterFire CLI
// output; regenerate with
//   flutterfire configure --project=roavvy-dev --ios-bundle-id=com.roavvy.dev \
//     --android-package-name=com.roavvy.dev --platforms=ios,android,web \
//     --out=lib/firebase/firebase_options_dev.dart
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// [FirebaseOptions] for the **roavvy-dev** project.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCIHgjbCmifp6gNgqP4FXmCdN2HfJ8iG_o',
    appId: '1:418872422426:web:ab35d57a5394702524a1a3',
    messagingSenderId: '418872422426',
    projectId: 'roavvy-dev',
    authDomain: 'roavvy-dev.firebaseapp.com',
    storageBucket: 'roavvy-dev.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAtcH2DPrhIxEe4s1kciMQ6D3zwV7_2-fI',
    appId: '1:418872422426:android:5c057d163a1af6a824a1a3',
    messagingSenderId: '418872422426',
    projectId: 'roavvy-dev',
    storageBucket: 'roavvy-dev.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDngKGu5e6-nvccEavLFEYF9xQV0YjimmA',
    appId: '1:418872422426:ios:c9182265c3d600ac24a1a3',
    messagingSenderId: '418872422426',
    projectId: 'roavvy-dev',
    storageBucket: 'roavvy-dev.firebasestorage.app',
    iosBundleId: 'com.roavvy.dev',
  );
}
