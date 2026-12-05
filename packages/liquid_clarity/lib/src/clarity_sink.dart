import 'package:liquid_analytics/liquid_analytics.dart';

import 'clarity_message_mapper.dart';
import 'clarity_recorder.dart';

/// A [LiquidSink] that annotates Microsoft Clarity session recordings with
/// liquid's screens, events and (optionally) user.
///
/// The recording itself is driven by [ClarityRecorder] and [LiquidClarity];
/// this sink only labels it. It forwards nothing while [ClarityRecorder.isActive]
/// is `false`, so events never reach Clarity without a `sessionReplay` grant,
/// in addition to the gate's own check for the message's category.
///
/// | liquid message | Clarity call |
/// |---|---|
/// | `track`    | `sendCustomEvent(name)` (properties are not sent) |
/// | `screen`   | `setCurrentScreenName(name)`, sanitized |
/// | `identify` | `setCustomUserId` per [ClarityUserIdPolicy] (none by default) + allowlisted traits as `setCustomTag` |
/// | `group`    | `setCustomTag(groupTagKey, id)`, only if [ClarityMessageMapper.groupTagKey] is set |
/// | `reset`    | `startNewSession`, and the remembered user is forgotten |
///
/// `alias` is not supported and not advertised.
///
/// The latest user id, tags and screen name are remembered while recording is
/// inactive and applied as soon as it starts, so a user who identified before
/// granting replay is still labelled.
class ClaritySink extends LiquidSink {
  /// Creates the sink for [recorder], which must be the same recorder given
  /// to [LiquidClarity].
  ClaritySink({
    required this.recorder,
    this.mapper = const ClarityMessageMapper(),
  });

  /// The recorder whose state gates delivery and whose client is called.
  final ClarityRecorder recorder;

  /// Converts and filters message fields for Clarity.
  final ClarityMessageMapper mapper;

  String? _userId;
  final Map<String, String> _tags = {};
  String? _screenName;
  bool _listening = false;

  @override
  String get id => 'clarity';

  @override
  Set<LiquidCapability> get capabilities => {
    LiquidCapability.track,
    LiquidCapability.screen,
    LiquidCapability.identify,
    if (mapper.groupTagKey != null) LiquidCapability.group,
    LiquidCapability.reset,
  };

  @override
  Future<void> init() async {
    if (_listening) return;
    recorder.addListener(_onRecorderChanged);
    _listening = true;
  }

  @override
  Future<void> deliver(LiquidMessage message) async {
    switch (message.type) {
      case LiquidMessageType.track:
        final event = mapper.eventName(message.name);
        if (event != null && recorder.isActive) {
          recorder.client.sendCustomEvent(event);
        }
      case LiquidMessageType.screen:
        final screen = mapper.screenName(message.name);
        if (screen == null) return;
        _screenName = screen;
        if (recorder.isActive) recorder.client.setCurrentScreenName(screen);
      case LiquidMessageType.identify:
        final userId = mapper.customUserId(message.userId ?? message.name);
        if (userId != null) _userId = userId;
        final tags = mapper.tagsForTraits(message.traits);
        _tags.addAll(tags);
        if (!recorder.isActive) return;
        if (userId != null) recorder.client.setCustomUserId(userId);
        tags.forEach(recorder.client.setCustomTag);
      case LiquidMessageType.group:
        final key = mapper.groupTagKey;
        final groupId = mapper.groupId(message.name);
        if (key == null || groupId == null) return;
        _tags[key] = groupId;
        if (recorder.isActive) recorder.client.setCustomTag(key, groupId);
      case LiquidMessageType.alias:
        return;
      case LiquidMessageType.reset:
        _userId = null;
        _tags.clear();
        if (recorder.isActive) recorder.client.startNewSession((_) {});
    }
  }

  void _onRecorderChanged() {
    if (!recorder.isActive) return;
    final client = recorder.client;
    final userId = _userId;
    if (userId != null) client.setCustomUserId(userId);
    _tags.forEach(client.setCustomTag);
    final screen = _screenName;
    if (screen != null) client.setCurrentScreenName(screen);
  }

  @override
  Future<void> dispose() async {
    if (!_listening) return;
    recorder.removeListener(_onRecorderChanged);
    _listening = false;
  }
}
