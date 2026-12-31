import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/app_row.dart';

/// One line of a native menu. With [sections] it opens a submenu and its [id]
/// is never sent.
class NativeMenuItem {
  const NativeMenuItem({
    this.id = '',
    required this.title,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.sections,
  });

  final String id;
  final String title;
  final String? subtitle;

  /// An SF Symbol name.
  final String? icon;
  final bool selected;
  final bool destructive;
  final List<List<NativeMenuItem>>? sections;

  Map<String, Object?> toMap() => {
        'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        if (icon != null) 'icon': icon,
        if (sections case final sections?)
          'sections': _sectionMaps(sections)
        else ...{
          'id': id,
          'selected': selected,
          'destructive': destructive,
        },
      };
}

List<List<Map<String, Object?>>> _sectionMaps(
  List<List<NativeMenuItem>> sections,
) =>
    [
      for (final section in sections) [for (final item in section) item.toMap()],
    ];

/// A list row (iOS only) whose value, chevrons and menu are a real UIButton
/// with a UIMenu. The button covers the whole row; Flutter draws only the
/// icon and the title under it.
class NativeMenuRow extends StatefulWidget {
  const NativeMenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.sections,
    required this.onSelected,
    this.divided = false,
    this.gestureBlockingPolicy = UiKitViewGestureBlockingPolicy.eager,
  });

  static const viewType = 'ca.papemosque.app/menu_button';

  /// UIScrollView's own wait before a touch goes to its content.
  static const touchDelay = Duration(milliseconds: 150);

  final String icon;
  final String title;

  /// The current choice, shown at the row's end.
  final String value;

  /// iOS draws a separator between sections.
  final List<List<NativeMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final bool divided;
  final UiKitViewGestureBlockingPolicy gestureBlockingPolicy;

  @override
  State<NativeMenuRow> createState() => _NativeMenuRowState();
}

class _NativeMenuRowState extends State<NativeMenuRow> {
  static const _fontSize = 15.0;

  /// A finger that moves at once scrolls the list. One that lifts, or rests
  /// for [NativeMenuRow.touchDelay], belongs to the button, which then sees
  /// the rest of the touch: press, slide to an item, let go.
  static final _touchHold = {
    Factory<OneSequenceGestureRecognizer>(
      () => LongPressGestureRecognizer(duration: NativeMenuRow.touchDelay),
    ),
  };

  MethodChannel? _channel;
  late Map<String, Object?> _args;
  String? _sent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NativeMenuRow old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  /// Sends the button what changed since it was last told.
  void _sync() {
    _args = {
      'value': widget.value,
      'fontSize': MediaQuery.textScalerOf(context).scale(_fontSize),
      'sections': _sectionMaps(widget.sections),
    };
    final channel = _channel;
    if (channel == null) return;
    final encoded = jsonEncode(_args);
    if (encoded == _sent) return;
    _sent = encoded;
    unawaited(channel.invokeMethod<void>('update', _args));
  }

  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('${NativeMenuRow.viewType}/$id')
      ..setMethodCallHandler((call) async {
        if (call.method == 'select' && mounted) {
          widget.onSelected(call.arguments as String);
        }
      });
    // The value may have changed while iOS was making the view.
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    // One node for VoiceOver, made by Flutter: touch exploration doesn't reach
    // a platform view inside a scrolling list (flutter/flutter#194389). It has
    // no tap action on purpose: VoiceOver then taps the screen there, which
    // opens the button's menu.
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      label: widget.title,
      value: widget.value,
      child: Stack(
        children: [
          AppListRow(
            divided: widget.divided,
            icon: widget.icon,
            title: widget.title,
            trailing: _valueSpace(context),
          ),
          Positioned.fill(
            child: UiKitView(
              viewType: NativeMenuRow.viewType,
              creationParams: _args,
              creationParamsCodec: const StandardMessageCodec(),
              gestureBlockingPolicy: widget.gestureBlockingPolicy,
              gestureRecognizers: _touchHold,
              onPlatformViewCreated: _created,
            ),
          ),
        ],
      ),
    );
  }

  /// Keeps the title clear of the button's value and chevrons; never visible.
  Widget _valueSpace(BuildContext context) {
    final chevrons = 5 + MediaQuery.textScalerOf(context).scale(_fontSize);
    return Visibility.maintain(
      visible: false,
      child: Padding(
        padding: EdgeInsets.only(right: chevrons),
        child: Text(
          widget.value,
          // San Francisco, as the button draws it.
          style: const TextStyle(
            fontFamily: 'CupertinoSystemText',
            fontSize: _fontSize,
          ),
        ),
      ),
    );
  }
}
