import 'package:flutter/material.dart';
import 'package:liquid_analytics/liquid_analytics.dart';

import 'recording_sink.dart';

/// Draggable debug panel listing recent liquid messages.
///
/// Intended for debug/profile builds. Pair with [RecordingSink]:
///
/// ```dart
/// final recording = RecordingSink();
/// final liquid = Liquid(sinks: [recording, ...], ...);
///
/// return Stack(
///   children: [
///     app,
///     if (kDebugMode) LiquidInspector(controller: recording.controller),
///   ],
/// );
/// ```
class LiquidInspector extends StatefulWidget {
  /// Creates an inspector bound to [controller].
  const LiquidInspector({
    super.key,
    required this.controller,
    this.initiallyExpanded = false,
    this.alignment = Alignment.bottomRight,
  });

  /// Message buffer to display.
  final InspectorController controller;

  /// Whether the panel starts open.
  final bool initiallyExpanded;

  /// Corner of the screen for the FAB / panel.
  final Alignment alignment;

  @override
  State<LiquidInspector> createState() => _LiquidInspectorState();
}

class _LiquidInspectorState extends State<LiquidInspector> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.alignment,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _expanded ? _buildPanel(context) : _buildFab(context),
        ),
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return FloatingActionButton.small(
          heroTag: 'liquid_inspector_fab',
          tooltip: 'Liquid inspector (${widget.controller.length})',
          onPressed: () => setState(() => _expanded = true),
          child: Badge(
            isLabelVisible: widget.controller.length > 0,
            label: Text('${widget.controller.length}'),
            child: const Icon(Icons.water_drop_outlined),
          ),
        );
      },
    );
  }

  Widget _buildPanel(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 320,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: theme.colorScheme.primaryContainer,
              child: ListTile(
                dense: true,
                title: const Text('Liquid inspector'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: widget.controller.clear,
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _expanded = false),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final items = widget.controller.messages.reversed.toList();
                  if (items.isEmpty) {
                    return const Center(child: Text('No events yet'));
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final m = items[index];
                      return _MessageTile(message: m);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message});

  final LiquidMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = '${message.type.name}'
        '${message.name != null ? ' · ${message.name}' : ''}';
    final subtitle = [
      if (message.properties.isNotEmpty) 'props=${message.properties}',
      if (message.traits.isNotEmpty) 'traits=${message.traits}',
      'category=${message.category.name}',
    ].join(' · ');

    return ListTile(
      dense: true,
      title: Text(title, style: theme.textTheme.bodyMedium),
      subtitle: Text(
        subtitle,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}
