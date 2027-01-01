import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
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
/// with a UIMenu. Flutter draws only the icon and the title under it.
class NativeMenuRow extends StatelessWidget {
  const NativeMenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.sections,
    required this.onSelected,
    this.divided = false,
  });

  final String icon;
  final String title;

  /// The current choice, shown at the row's end.
  final String value;

  /// iOS draws a separator between sections.
  final List<List<NativeMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final bool divided;

  @override
  Widget build(BuildContext context) {
    return NativeMenuButton(
      label: title,
      value: value,
      buttonText: value,
      inset: AppSpace.rowPaddingH,
      sections: sections,
      onSelected: onSelected,
      child: AppListRow(
        divided: divided,
        icon: icon,
        title: title,
        trailing: NativeMenuSpace(text: value),
      ),
    );
  }
}

/// Lays a UIButton that opens a UIMenu over all of [child] (iOS only). The
/// button draws [buttonText] and the pop-up chevrons at its trailing edge.
class NativeMenuButton extends StatefulWidget {
  const NativeMenuButton({
    super.key,
    required this.label,
    required this.value,
    this.buttonText = '',
    required this.inset,
    required this.sections,
    required this.onSelected,
    required this.child,
  });

  static const viewType = 'ca.papemosque.app/menu_button';

  /// UIScrollView's own wait before a touch goes to its content.
  static const touchDelay = Duration(milliseconds: 150);

  /// What VoiceOver reads.
  final String label;
  final String value;
  final String buttonText;

  /// From the chevrons to [child]'s trailing edge.
  final double inset;
  final List<List<NativeMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final Widget child;

  @override
  State<NativeMenuButton> createState() => _NativeMenuButtonState();
}

const _fontSize = 15.0;

class _NativeMenuButtonState extends State<NativeMenuButton> {
  /// A finger that moves at once scrolls the list. One that lifts, or rests
  /// for [NativeMenuButton.touchDelay], belongs to the button, which then sees
  /// the rest of the touch: press, slide to an item, let go.
  static final _touchHold = {
    Factory<OneSequenceGestureRecognizer>(
      () => LongPressGestureRecognizer(duration: NativeMenuButton.touchDelay),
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
  void didUpdateWidget(NativeMenuButton old) {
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
      'value': widget.buttonText,
      'inset': widget.inset,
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
    _channel = MethodChannel('${NativeMenuButton.viewType}/$id')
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
      label: widget.label,
      value: widget.value,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: UiKitView(
              viewType: NativeMenuButton.viewType,
              creationParams: _args,
              creationParamsCodec: const StandardMessageCodec(),
              gestureBlockingPolicy: UiKitViewGestureBlockingPolicy.eager,
              gestureRecognizers: _touchHold,
              onPlatformViewCreated: _created,
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps what Flutter draws clear of the button's text and chevrons; never
/// visible.
class NativeMenuSpace extends StatelessWidget {
  const NativeMenuSpace({super.key, this.text = ''});

  final String text;

  @override
  Widget build(BuildContext context) {
    final chevrons = 5 + MediaQuery.textScalerOf(context).scale(_fontSize);
    return Visibility.maintain(
      visible: false,
      child: Padding(
        padding: EdgeInsets.only(right: chevrons),
        child: Text(
          text,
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
