import 'package:hive_flutter/hive_flutter.dart';

/// Owns the shared authentication box connection for the lifetime of the app.
///
/// Hive's web adapter uses IndexedDB. Sharing the in-flight open future avoids
/// concurrent `openBox` calls returning competing connections during startup
/// or when authentication and dashboard services access the session together.
class AuthStorage {
  AuthStorage._();

  static const String _authBoxName = 'authBox';
  static Future<Box>? _openingAuthBox;

  static Future<Box> openAuthBox() {
    if (Hive.isBoxOpen(_authBoxName)) {
      final box = Hive.box(_authBoxName);
      if (box.isOpen) return Future<Box>.value(box);
    }

    final pendingOpen = _openingAuthBox;
    if (pendingOpen != null) return pendingOpen;

    final opening = Hive.openBox(_authBoxName);
    _openingAuthBox = opening;
    return opening.whenComplete(() {
      if (identical(_openingAuthBox, opening)) {
        _openingAuthBox = null;
      }
    });
  }
}
