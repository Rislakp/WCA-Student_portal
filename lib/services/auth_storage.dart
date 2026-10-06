import 'dart:async';

import 'package:hive_flutter/hive_flutter.dart';

/// Owns the shared authentication box connection for the lifetime of the app.
///
/// Hive's web adapter uses IndexedDB. Sharing the in-flight open future avoids
/// concurrent `openBox` calls returning competing connections during startup
/// or when authentication and dashboard services access the session together.
class AuthStorage {
  AuthStorage._();

  static const String _authBoxName = 'authBox';
  static Future<void>? _hiveInitialization;
  static Future<Box>? _openingAuthBox;
  static Future<void> _operationTail = Future<void>.value();

  /// Initializes Hive once for the running app. Call before runApp.
  static Future<void> initialize() {
    return _hiveInitialization ??= Hive.initFlutter();
  }

  static Future<Box> _openAuthBox() async {
    await _hiveInitialization;
    if (Hive.isBoxOpen(_authBoxName)) {
      final box = Hive.box(_authBoxName);
      if (box.isOpen) return box;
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

  /// Runs an auth-box operation in order and recovers once if IndexedDB
  /// reports that its connection is closing. Serializing access ensures the
  /// stale connection is closed only after the failing operation has ended.
  static Future<T> withAuthBox<T>(Future<T> Function(Box box) operation) {
    final previousOperation = _operationTail;
    final releaseOperation = Completer<void>();
    _operationTail = releaseOperation.future;
    return _runQueued(previousOperation, releaseOperation, operation);
  }

  static Future<T> _runQueued<T>(
    Future<void> previousOperation,
    Completer<void> releaseOperation,
    Future<T> Function(Box box) operation,
  ) async {
    await previousOperation;
    try {
      final box = await _openAuthBox();
      try {
        return await operation(box);
      } catch (error) {
        if (!_isConnectionClosingError(error)) rethrow;

        // No other auth-box operation can be active while this queue slot is
        // held. Closing unregisters the stale Box so Hive can open a fresh IDB
        // connection before retrying the same idempotent storage operation.
        await box.close();
        _openingAuthBox = null;
        final reopenedBox = await _openAuthBox();
        return await operation(reopenedBox);
      }
    } finally {
      releaseOperation.complete();
    }
  }

  static bool _isConnectionClosingError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('invalidstateerror') ||
        message.contains('database connection is closing');
  }

  static Future<T?> read<T>(String key) =>
      withAuthBox((box) async => box.get(key) as T?);

  static Future<void> write(String key, dynamic value) =>
      withAuthBox((box) => box.put(key, value));

  static Future<void> writeAll(Map<String, dynamic> values) =>
      withAuthBox((box) => box.putAll(values));

  static Future<void> clear() => withAuthBox((box) => box.clear());

  static Future<void> waitForIdle() => _operationTail;
}
