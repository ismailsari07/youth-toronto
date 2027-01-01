import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native_menu.dart';

/// One UIKit control (iOS only; ios/Runner/NativeUI/ControlView.swift), as big
/// as its parent lets it be. It draws and reports; the app keeps the value.
/// Carries no semantics: the caller gives VoiceOver a Flutter node
/// (flutter/flutter#194389).
class NativeControl extends StatefulWidget {
  /// A UISwitch, at the trailing edge. Sends a bool.
  NativeControl.toggle({super.key, required bool on, this.enabled = true, required this.onEvent})
      : args = {'kind': 'switch', 'on': on},
        slides = true;

  /// A UISegmentedControl. Sends the chosen place.
  NativeControl.segmented({
    super.key,
    required List<String> labels,
    required int index,
    required this.onEvent,
  })  : args = {'kind': 'segmented', 'labels': labels, 'index': index},
        enabled = true,
        slides = true;

  /// A round UIButton with an SF Symbol, glass from iOS 26. Sends null.
  NativeControl.button({super.key, required String symbol, required this.onEvent})
      : args = {'kind': 'button', 'symbol': symbol},
        enabled = true,
        slides = false;

  static const viewType = 'ca.papemosque.app/control';

  /// Room around the control for its glass to grow; outside this widget's box,
  /// so touches there stay the content's.
  static const margin = 12.0;

  final Map<String, Object?> args;
  final bool enabled;

  /// Whether a sideways slide belongs to the control.
  final bool slides;
  final ValueChanged<Object?> onEvent;

  @override
  State<NativeControl> createState() => _NativeControlState();
}

class _NativeControlState extends State<NativeControl> {
  /// As on [NativeMenuButton]: a finger that moves at once scrolls the page
  /// (or swipes back); one that lifts or rests is the control's.
  static final _hold = Factory<LongPressGestureRecognizer>(
    () => LongPressGestureRecognizer(duration: NativeMenuButton.touchDelay),
  );
  static final _holding = <Factory<OneSequenceGestureRecognizer>>{_hold};
  static final _sliding = <Factory<OneSequenceGestureRecognizer>>{
    _hold,
    Factory<HorizontalDragGestureRecognizer>(HorizontalDragGestureRecognizer.new),
  };

  MethodChannel? _channel;
  String? _sent;

  Map<String, Object?> get _args => {
        ...widget.args,
        'enabled': widget.enabled,
        'margin': NativeControl.margin,
      };

  @override
  void didUpdateWidget(NativeControl old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  void _sync({bool force = false}) {
    final channel = _channel;
    if (channel == null) return;
    final args = _args;
    final encoded = jsonEncode(args);
    if (!force && encoded == _sent) return;
    _sent = encoded;
    unawaited(channel.invokeMethod<void>('update', args));
  }

  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('${NativeControl.viewType}/$id')
      ..setMethodCallHandler((call) async {
        if (call.method != 'event' || !mounted) return;
        widget.onEvent(call.arguments);
        // The control has moved already: say again what the app has, in case
        // it didn't follow.
        WidgetsBinding.instance
          ..addPostFrameCallback((_) {
            if (mounted) _sync(force: true);
          })
          ..scheduleFrame();
      });
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          left: -NativeControl.margin,
          right: -NativeControl.margin,
          top: -NativeControl.margin,
          bottom: -NativeControl.margin,
          child: ExcludeSemantics(
            child: IgnorePointer(
              ignoring: !widget.enabled,
              child: UiKitView(
                viewType: NativeControl.viewType,
                creationParams: _args,
                creationParamsCodec: const StandardMessageCodec(),
                gestureBlockingPolicy: UiKitViewGestureBlockingPolicy.eager,
                gestureRecognizers: widget.slides ? _sliding : _holding,
                onPlatformViewCreated: _created,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
