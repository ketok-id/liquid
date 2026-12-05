import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

/// Modal bottom sheet with per-category consent toggles.
///
/// Use when you need finer control than [LiquidConsentBanner] (analytics vs
/// marketing vs personalization).
///
/// [ConsentCategory.sessionReplay] is not shown by default, since most apps
/// have no replay integration and a toggle for it would describe something
/// that does not happen. Add it to [categories] when the app records sessions:
///
/// ```dart
/// await showLiquidConsentSheet(
///   context: context,
///   controller: liquid.consent,
///   categories: const [
///     ConsentCategory.analytics,
///     ConsentCategory.sessionReplay,
///   ],
/// );
/// ```
///
/// ```dart
/// await showLiquidConsentSheet(
///   context: context,
///   controller: liquid.consent,
/// );
/// ```
Future<void> showLiquidConsentSheet({
  required BuildContext context,
  required ConsentController controller,
  List<ConsentCategory> categories = const [
    ConsentCategory.analytics,
    ConsentCategory.marketing,
    ConsentCategory.personalization,
  ],
  String title = 'Privacy preferences',
  String saveLabel = 'Save',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => LiquidConsentSheet(
      controller: controller,
      categories: categories,
      title: title,
      saveLabel: saveLabel,
      onSave: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Bottom-sheet body for granular consent choices.
class LiquidConsentSheet extends StatefulWidget {
  /// Creates a consent sheet body.
  const LiquidConsentSheet({
    super.key,
    required this.controller,
    required this.categories,
    this.title = 'Privacy preferences',
    this.saveLabel = 'Save',
    this.onSave,
    this.labels = const {},
    this.descriptions = const {},
  });

  /// Consent controller to mutate.
  final ConsentController controller;

  /// Categories to show (never includes necessary).
  final List<ConsentCategory> categories;

  /// Sheet title.
  final String title;

  /// Primary action label.
  final String saveLabel;

  /// Called after Save (e.g. pop the sheet).
  final VoidCallback? onSave;

  /// Optional display labels per category.
  final Map<ConsentCategory, String> labels;

  /// Optional descriptions per category.
  final Map<ConsentCategory, String> descriptions;

  @override
  State<LiquidConsentSheet> createState() => _LiquidConsentSheetState();
}

class _LiquidConsentSheetState extends State<LiquidConsentSheet> {
  late final Map<ConsentCategory, bool> _draft;

  @override
  void initState() {
    super.initState();
    _draft = {
      for (final c in widget.categories)
        c: widget.controller.statusOf(c) == ConsentStatus.granted,
    };
  }

  String _label(ConsentCategory c) =>
      widget.labels[c] ??
      switch (c) {
        ConsentCategory.analytics => 'Analytics',
        ConsentCategory.marketing => 'Marketing',
        ConsentCategory.personalization => 'Personalization',
        ConsentCategory.sessionReplay => 'Session recording',
        ConsentCategory.necessary => 'Necessary',
      };

  String _description(ConsentCategory c) =>
      widget.descriptions[c] ??
      switch (c) {
        ConsentCategory.analytics =>
          'Help us understand how the app is used (funnels, crashes, feature usage).',
        ConsentCategory.marketing =>
          'Measure campaigns and advertising performance.',
        ConsentCategory.personalization =>
          'Tailor content and experiments to you.',
        ConsentCategory.sessionReplay =>
          'Record your screen while you use the app so we can replay '
              'sessions and fix problems.',
        ConsentCategory.necessary => 'Required for the app to work.',
      };

  void _save() {
    for (final entry in _draft.entries) {
      if (entry.value) {
        widget.controller.grant(entry.key);
      } else {
        widget.controller.deny(entry.key);
      }
    }
    widget.onSave?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories =
        widget.categories.where((c) => c != ConsentCategory.necessary).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final c in categories) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_label(c)),
                subtitle: Text(_description(c)),
                value: _draft[c] ?? false,
                onChanged: (v) => setState(() => _draft[c] = v),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _save,
              child: Text(widget.saveLabel),
            ),
          ],
        ),
      ),
    );
  }
}
