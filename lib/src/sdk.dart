import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Shared method channel used by platform implementations and tests.
const amapSdkChannel = MethodChannel('dev.hscw.amap_flutter_bridge/sdk');

// Before the first decision, native implementations enforce initialization.
// A refusal invalidates views and pending work, even if consent returns quickly.
final mapSession = ValueNotifier<int?>(0);
int _generation = 0;
bool _initializationRequested = false;

PlatformException _denied() => PlatformException(code: 'privacy_not_agreed');

/// Initializes the native AMap SDK using the host application's key and consent.
class AMapSdk {
  /// Returns the platform SDK version after configuration. Map rendering and
  /// search responses are reported separately by the corresponding APIs.
  ///
  /// Passing false also withdraws previous consent and closes existing maps.
  /// A new successful initialization is required to use the services again.
  static Future<String> initialize({
    required String apiKey,
    required bool privacyAgreed,
  }) async {
    if (!privacyAgreed) {
      _generation++;
      mapSession.value = null;
      if (_initializationRequested) {
        await amapSdkChannel
            .invokeMethod<void>('revokePrivacyConsent')
            .timeout(const Duration(seconds: 10));
      }
      throw _denied();
    }
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw ArgumentError.value(
        'empty',
        'apiKey',
        'A platform Key is required',
      );
    }
    final generation = _generation;
    _initializationRequested = true;
    final version = await amapSdkChannel
        .invokeMethod<String>('initialize', {
          'apiKey': key,
          'privacyAgreed': true,
        })
        .timeout(const Duration(seconds: 10));
    if (generation != _generation) throw _denied();
    if (version == null) throw PlatformException(code: 'native_error');
    mapSession.value = generation;
    return version;
  }
}

// Stop waiting immediately when consent is withdrawn. The SDK might still
// finish its request, but no result from that session can reach the caller.
Future<T?> invokeMapService<T>(String method, Map<String, Object> args) async {
  if (mapSession.value == null) throw _denied();
  final revoked = Completer<Never>();
  void cancel() {
    if (!revoked.isCompleted) revoked.completeError(_denied());
  }

  mapSession.addListener(cancel);
  try {
    return await Future.any<T?>([
      amapSdkChannel.invokeMethod<T>(method, args),
      revoked.future,
    ]).timeout(const Duration(seconds: 16));
  } finally {
    mapSession.removeListener(cancel);
  }
}
