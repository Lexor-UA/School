import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Reference-counted screen brightness booster used when presenting QR passes
/// poolside so scanners read passes effortlessly even in bright sunlight.
class ScreenBrightnessService with WidgetsBindingObserver {
  ScreenBrightnessService._();

  static final ScreenBrightnessService instance = ScreenBrightnessService._();

  static const MethodChannel _channel = MethodChannel(
    'city.swim.school/screen_brightness',
  );

  final Set<int> _activeTokens = <int>{};
  int _nextToken = 1;
  bool _observerAttached = false;
  bool _isChannelBoosted = false;

  /// Whether at least one QR pass surface currently holds an active boost.
  bool get isBoosted => _activeTokens.isNotEmpty;

  @visibleForTesting
  int get activeTokenCount => _activeTokens.length;

  /// Requests temporary 100% brightness and returns a token for [releaseBoost].
  int acquireBoost() {
    final token = _nextToken++;
    final wasEmpty = _activeTokens.isEmpty;
    _activeTokens.add(token);
    _ensureObserver();
    if (wasEmpty) {
      unawaited(_applyMax());
    }
    return token;
  }

  /// Releases a previously acquired boost token and restores system brightness
  /// once no QR pass surface remains active.
  Future<void> releaseBoost(int token) async {
    final removed = _activeTokens.remove(token);
    if (!removed) return;
    if (_activeTokens.isEmpty) {
      await _restore();
    }
  }

  /// Reads the current window/screen brightness from the platform channel, or
  /// `null` when unavailable in headless tests/web.
  Future<double?> getBrightness() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getBrightness');
      if (raw is num) return raw.toDouble();
    } catch (_) {}
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (_isChannelBoosted) {
        unawaited(_restore());
      }
    } else if (_activeTokens.isNotEmpty && !_isChannelBoosted) {
      unawaited(_applyMax());
    }
  }

  void _ensureObserver() {
    if (_observerAttached) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    } catch (_) {}
  }

  Future<void> _applyMax() async {
    if (_activeTokens.isEmpty) return;
    _isChannelBoosted = true;
    try {
      await _channel.invokeMethod<bool>('boostMax');
    } on MissingPluginException {
      // Headless tests and unsupported platforms safely ignore native boost.
    } on PlatformException {
      // Ignore transient platform window errors.
    } catch (_) {}
  }

  Future<void> _restore() async {
    _isChannelBoosted = false;
    try {
      await _channel.invokeMethod<bool>('restore');
    } on MissingPluginException {
      // Headless tests and unsupported platforms safely ignore native boost.
    } on PlatformException {
      // Ignore transient platform window errors.
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTest() {
    _activeTokens.clear();
    _isChannelBoosted = false;
    if (_observerAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _observerAttached = false;
    }
  }
}
