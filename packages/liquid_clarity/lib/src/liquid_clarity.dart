import 'package:flutter/widgets.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import 'clarity_recorder.dart';

/// Starts Microsoft Clarity's session recorder only once
/// `ConsentCategory.sessionReplay` is granted, and pauses it when the grant
/// is withdrawn.
///
/// Place it at the root, above `MaterialApp`, as Clarity expects:
///
/// ```dart
/// final recorder = ClarityRecorder(
///   config: ClarityConfig(projectId: 'your-project-id'),
/// );
///
/// runApp(
///   LiquidClarity(
///     recorder: recorder,
///     consent: liquid.consent,
///     child: const MyApp(),
///   ),
/// );
/// ```
///
/// Until replay is granted, [child] is built on its own and the Clarity SDK is
/// never initialized. On the first grant, Clarity's root widget is inserted
/// above [child]. [child] is moved under a global key, so its state survives
/// the change.
class LiquidClarity extends StatefulWidget {
  /// Creates the consent-driven Clarity root.
  const LiquidClarity({
    super.key,
    required this.recorder,
    required this.consent,
    required this.child,
  });

  /// The recorder shared with [ClaritySink].
  final ClarityRecorder recorder;

  /// The consent state to follow, typically `liquid.consent`.
  final ConsentController consent;

  /// The app.
  final Widget child;

  @override
  State<LiquidClarity> createState() => _LiquidClarityState();
}

class _LiquidClarityState extends State<LiquidClarity> {
  final GlobalKey _childKey = GlobalKey(debugLabel: 'LiquidClarity.child');

  @override
  void initState() {
    super.initState();
    widget.recorder.syncWith(widget.consent);
    widget.consent.addListener(_onConsentChanged);
    widget.recorder.addListener(_onRecorderChanged);
  }

  @override
  void didUpdateWidget(LiquidClarity oldWidget) {
    super.didUpdateWidget(oldWidget);
    final consentChanged = oldWidget.consent != widget.consent;
    final recorderChanged = oldWidget.recorder != widget.recorder;
    if (consentChanged) {
      oldWidget.consent.removeListener(_onConsentChanged);
      widget.consent.addListener(_onConsentChanged);
    }
    if (recorderChanged) {
      oldWidget.recorder.removeListener(_onRecorderChanged);
      widget.recorder.addListener(_onRecorderChanged);
    }
    // A rebuild follows didUpdateWidget, so the recorder's notification
    // needs no setState here.
    if (consentChanged || recorderChanged) {
      widget.recorder.syncWith(widget.consent);
    }
  }

  void _onConsentChanged() => widget.recorder.syncWith(widget.consent);

  void _onRecorderChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.consent.removeListener(_onConsentChanged);
    widget.recorder.removeListener(_onRecorderChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recorder = widget.recorder;
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    if (!recorder.isStarted) return child;
    return recorder.client.wrap(child: child, config: recorder.config);
  }
}
