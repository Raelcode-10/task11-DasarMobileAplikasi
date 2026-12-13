import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return android;
    }
    throw UnsupportedError(
      'DefaultFirebaseOptions hanya dikonfigurasi untuk Android.',
    );
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDCDgMK4ey6Be8m6PC_ajYzZsmdvASBiow',
    appId: '1:770378797157:android:44add77ca74f8cc54d768c',
    messagingSenderId: '770378797157',
    projectId: 'task9-flutter-3257b',
    storageBucket: 'task9-flutter-3257b.firebasestorage.app',
  );
}