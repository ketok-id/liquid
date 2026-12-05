import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:flutter/widgets.dart';

/// A thin, instance-based facade over Microsoft Clarity's static API.
///
/// Clarity exposes everything as static methods on `Clarity`, which cannot be
/// faked by implementing the vendor type the way the other liquid adapters
/// are tested. Every Clarity call in this package goes through this class
/// instead, so tests can substitute a fake that `implements ClarityClient`.
/// Each method forwards unchanged, so a signature change in `clarity_flutter`
/// still breaks the build here rather than failing at runtime.
///
/// All methods must be called on the UI isolate, as Clarity requires.
class ClarityClient {
  /// Creates the default client, which calls the real Clarity SDK.
  const ClarityClient();

  /// Wraps [child] in Clarity's root widget, which initializes the SDK when it
  /// is first inserted into the tree and forwards app lifecycle changes.
  Widget wrap({required Widget child, required ClarityConfig config}) =>
      ClarityWidget(app: child, clarityConfig: config);

  /// Forwards to `Clarity.consent`. [adsStorage] only has an effect on
  /// Android.
  ///
  /// Denying [analyticsStorage] does **not** stop recording: Clarity keeps
  /// capturing and only stops persisting its user id across sessions. Use
  /// [pause] to stop capture.
  bool consent({required bool adsStorage, required bool analyticsStorage}) =>
      Clarity.consent(adsStorage, analyticsStorage);

  /// Forwards to `Clarity.pause`. Honoured even before initialization.
  bool pause() => Clarity.pause();

  /// Forwards to `Clarity.resume`.
  bool resume() => Clarity.resume();

  /// Forwards to `Clarity.setCustomUserId`.
  bool setCustomUserId(String customUserId) =>
      Clarity.setCustomUserId(customUserId);

  /// Forwards to `Clarity.setCustomTag`.
  bool setCustomTag(String key, String value) =>
      Clarity.setCustomTag(key, value);

  /// Forwards to `Clarity.sendCustomEvent`.
  bool sendCustomEvent(String value) => Clarity.sendCustomEvent(value);

  /// Forwards to `Clarity.setCurrentScreenName`. `null` resets it to
  /// Clarity's automatic screen name.
  bool setCurrentScreenName(String? screenName) =>
      Clarity.setCurrentScreenName(screenName);

  /// Forwards to `Clarity.startNewSession`, ending the current session.
  bool startNewSession(void Function(String sessionId) onStarted) =>
      Clarity.startNewSession(onStarted);

  /// Forwards to `Clarity.getCurrentSessionUrl`; `null` until a session has
  /// started.
  String? getCurrentSessionUrl() => Clarity.getCurrentSessionUrl();
}
