/// The kinds of messages a [LiquidSink] is able to handle.
///
/// A sink advertises its capabilities so the client can skip sinks that cannot
/// process a given message type (e.g. a lightweight sink that only supports
/// `track` will never be asked to `group`).
enum LiquidCapability {
  /// Handles `track` (custom named events).
  track,

  /// Handles `screen`/page-view events.
  screen,

  /// Handles `identify` (associating a user id + traits).
  identify,

  /// Handles `group` (associating a user with an account/organization).
  group,

  /// Handles `alias` (merging an anonymous id into a known id).
  alias,

  /// Handles `reset` (clearing the current user/session).
  reset,
}
