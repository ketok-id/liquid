import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import 'clarity_client.dart';

/// Owns the state of Clarity's session recorder and keeps it in line with
/// liquid's consent decisions.
///
/// liquid's consent gate only governs messages. Clarity records the screen
/// natively, outside the pipeline, so this class is what enforces consent for
/// the recording itself:
///
/// | `ConsentCategory.sessionReplay` | Recorder |
/// |---|---|
/// | not granted, never started | Clarity is never initialized; nothing is captured |
/// | granted | Clarity is initialized (once) and recording |
/// | revoked after starting | `Clarity.pause()`, and its analytics storage consent is withdrawn |
/// | granted again | `Clarity.resume()` |
///
/// "Granted" follows [ConsentController.decisionFor], so under an opt-out
/// policy (`requireOptIn: false`) an undecided category counts as granted and
/// recording starts immediately.
///
/// Clarity has no way to stop for good once started, so a revocation pauses
/// for the rest of the process; on the next launch, a denied category means
/// Clarity is never initialized at all.
///
/// Share one recorder between [LiquidClarity], which inserts the SDK into the
/// widget tree, and [ClaritySink], which forwards events while recording.
class ClarityRecorder extends ChangeNotifier {
  /// Creates a recorder for the Clarity project in [config].
  ///
  /// [adsCategory] decides Clarity's ads storage consent (Android only);
  /// `null` always withholds it.
  ClarityRecorder({
    required this.config,
    this.client = const ClarityClient(),
    this.adsCategory = ConsentCategory.marketing,
  });

  /// The Clarity configuration used when the SDK is first started.
  final ClarityConfig config;

  /// The Clarity facade every call goes through.
  final ClarityClient client;

  /// The liquid category whose grant is passed as Clarity's ads storage
  /// consent, or `null` to never grant it.
  final ConsentCategory? adsCategory;

  static const Object _consentReason = #consent;

  bool _started = false;
  bool _replayGranted = false;
  bool _clientPaused = false;
  final Set<Object> _pauseReasons = {};

  /// Whether Clarity has been started. Once `true` it stays `true` for the
  /// rest of the process, because Clarity cannot be shut down.
  bool get isStarted => _started;

  /// Whether session replay is currently consented to and Clarity is started.
  ///
  /// [ClaritySink] forwards messages only while this is `true`; it stays
  /// `true` while recording is paused for a sensitive route.
  bool get isActive => _started && _replayGranted;

  /// Whether Clarity is capturing the screen right now.
  bool get isRecording => isActive && _pauseReasons.isEmpty;

  /// The URL of the current Clarity recording, or `null` when there is none.
  String? get sessionUrl => _started ? client.getCurrentSessionUrl() : null;

  /// Reads the current decisions from [consent] and applies them.
  void syncWith(ConsentController consent) {
    final ads = adsCategory;
    applyConsent(
      replayGranted:
          consent.decisionFor(ConsentCategory.sessionReplay) ==
          ConsentStatus.granted,
      adsGranted:
          ads != null && consent.decisionFor(ads) == ConsentStatus.granted,
    );
  }

  /// Applies a consent decision to the recorder. Prefer [syncWith], which
  /// derives both flags from a [ConsentController].
  void applyConsent({required bool replayGranted, required bool adsGranted}) {
    final wasActive = isActive;
    if (replayGranted) {
      _pauseReasons.remove(_consentReason);
      _started = true;
      _replayGranted = true;
      // Both calls may land before the SDK has initialized; Clarity stores
      // pre-init consent and pause state and applies them when it starts.
      client.consent(adsStorage: adsGranted, analyticsStorage: true);
      _applyPause();
    } else {
      _replayGranted = false;
      if (!_started) return;
      _pauseReasons.add(_consentReason);
      _applyPause();
      client.consent(adsStorage: false, analyticsStorage: false);
    }
    if (isActive != wasActive) notifyListeners();
  }

  /// Pauses recording on behalf of [reason] (for example a route observer)
  /// until [resumeFor] is called with the same reason. Recording resumes only
  /// once every reason has been lifted and consent is granted.
  void pauseFor(Object reason) {
    if (_pauseReasons.add(reason)) _applyPause();
  }

  /// Lifts a pause previously requested with [pauseFor].
  void resumeFor(Object reason) {
    if (_pauseReasons.remove(reason)) _applyPause();
  }

  void _applyPause() {
    // Until Clarity has been started there is nothing to pause. A reason
    // recorded now is applied the moment consent starts it.
    if (!_started) return;
    final shouldPause = _pauseReasons.isNotEmpty;
    if (shouldPause && !_clientPaused) {
      client.pause();
      _clientPaused = true;
    } else if (!shouldPause && _clientPaused) {
      client.resume();
      _clientPaused = false;
    }
  }
}
