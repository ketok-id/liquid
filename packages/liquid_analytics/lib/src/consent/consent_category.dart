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
}
