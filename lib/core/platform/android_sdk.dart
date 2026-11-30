import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Android `Build.VERSION.SDK_INT`. Widget tests override [androidSdkProvider].
abstract class AndroidSdk {
  const AndroidSdk();

  Future<int> get sdkInt;
}

const androidSdkChannelName = 'moonbase/device';

class MethodChannelAndroidSdk implements AndroidSdk {
  const MethodChannelAndroidSdk({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(androidSdkChannelName);

  final MethodChannel _channel;

  @override
  Future<int> get sdkInt async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return 0;
    final value = await _channel.invokeMethod<int>('androidSdkInt');
    return value ?? 0;
  }
}

final androidSdkProvider = Provider<AndroidSdk>(
  (ref) => const MethodChannelAndroidSdk(),
);
