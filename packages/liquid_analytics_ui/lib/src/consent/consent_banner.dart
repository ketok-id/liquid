import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// Compact bottom banner for GDPR-style analytics opt-in.
///
/// Rebuilds from [controller] and hides itself once every [categories] entry
/// has a decision (granted or denied). Wire Accept/Reject to
/// [ConsentController.grant] / [ConsentController.deny].
///
/// ```dart
/// Stack(
///   children: [
///     app,
///     Align(
///       alignment: Alignment.bottomCenter,
///       child: LiquidConsentBanner(
///         controller: liquid.consent,
///         onAccept: () => liquid.consent.grant(ConsentCategory.analytics),
///         onReject: () => liquid.consent.deny(ConsentCategory.analytics),
///       ),
///     ),
///   ],
/// );
/// ```
class LiquidConsentBanner extends StatelessWidget {
  /// Creates a consent banner.
  const LiquidConsentBanner({
    super.key,
    required this.controller,
    required this.onAccept,
    required this.onReject,
    this.categories = const [ConsentCategory.analytics],
    this.title = 'We use analytics',
    this.message =
        'We collect anonymous usage data to improve the app. You can change '
            'this anytime in settings.',
    this.acceptLabel = 'Accept',
    this.rejectLabel = 'Reject',
    this.padding = const EdgeInsets.all(16),
  });

  /// Consent state to observe.
  final ConsentController controller;

  /// Categories that must be decided before the banner hides.
  final List<ConsentCategory> categories;

  /// Called when the user accepts (typically grant analytics).
  final VoidCallback onAccept;

  /// Called when the user rejects.
  final VoidCallback onReject;

  /// Banner title.
  final String title;

  /// Body copy.
  final String message;

  /// Accept button label.
  final String acceptLabel;

  /// Reject button label.
  final String rejectLabel;

  /// Outer padding.
  final EdgeInsetsGeometry padding;

  bool get _needsDecision => categories.any((c) => !controller.isDecided(c));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!_needsDecision) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Material(
          elevation: 8,
          color: theme.colorScheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(message, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton(
                        onPressed: onReject,
                        child: Text(rejectLabel),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: onAccept,
                        child: Text(acceptLabel),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
