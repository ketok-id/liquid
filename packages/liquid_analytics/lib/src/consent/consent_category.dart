/// The privacy categories an event can belong to.
///
/// Categories are the unit that the [ConsentController] gates on: every message
/// carries exactly one category, and the user grants or denies consent per
/// category. [necessary] is always allowed and cannot be revoked — use it only
/// for events genuinely required for the app to function.
enum ConsentCategory {
  /// Strictly necessary events. Always delivered, never gated.
  necessary,

  /// Product/usage analytics (screen views, feature usage, funnels).
  analytics,

  /// Marketing, attribution and advertising events.
  marketing,

  /// Personalization and A/B testing.
  personalization,

  /// Session replay: recording what the user sees and does on screen so a
  /// session can be played back (for example Microsoft Clarity or PostHog
  /// session replay).
  ///
  /// Kept apart from [analytics] because a recording captures far more than
  /// an event does, so it warrants its own opt-in. A replay integration should
  /// not start recording until this category is granted, and should stop or
  /// pause when it is revoked; liquid's gate only governs messages, not a
  /// vendor's native recorder.
  sessionReplay,
}
