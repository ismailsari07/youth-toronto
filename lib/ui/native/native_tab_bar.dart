import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/app_tab_bar.dart';

/// UIKit's own tab bar (iOS only; ios/Runner/NativeUI/TabBarView.swift). From
/// iOS 26 its glass shows the Flutter content passing under it, so use it with
/// `Scaffold(extendBody: true)`.
class NativeTabBar extends StatefulWidget {
  const NativeTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  static const viewType = 'ca.papemosque.app/tab_bar';

  /// The view reaches this far above the bar: Flutter cuts a platform view at
  /// its edge, and the glass grows a little when touched. Touches there still
  /// belong to the content, because it's outside this widget's box.
  static const headroom = 24.0;

  final List<AppTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  State<NativeTabBar> createState() => _NativeTabBarState();
}

class _NativeTabBarState extends State<NativeTabBar> {
  /// Every touch on the bar is the bar's, sliding along it too.
  static final _allTouches = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };

  MethodChannel? _channel;
  String? _sent;

  /// What iOS measured; until it has, the height UITabBarController uses.
  double? _height;

  @override
  void didUpdateWidget(NativeTabBar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  Map<String, Object?> get _args => {
        'tabs': [
          for (final t in widget.tabs)
            {'icon': t.symbol, 'label': t.label, 'badge': t.badge != null},
        ],
        'index': widget.index,
      };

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
    _channel = MethodChannel('${NativeTabBar.viewType}/$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        switch (call.method) {
          case 'select':
            widget.onSelect(call.arguments as int);
            // The bar has moved already: say again what is open, in case the
            // app stayed where it was.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _sync(force: true);
            });
            WidgetsBinding.instance.scheduleFrame();
          case 'height':
            setState(() => _height = (call.arguments as num).toDouble());
        }
      });
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final height = _height ?? 49 + MediaQuery.viewPaddingOf(context).bottom;
    final texts = MaterialLocalizations.of(context);
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: -NativeTabBar.headroom,
            bottom: 0,
            child: ExcludeSemantics(
              child: UiKitView(
                viewType: NativeTabBar.viewType,
                creationParams: _args,
                creationParamsCodec: const StandardMessageCodec(),
                gestureBlockingPolicy: UiKitViewGestureBlockingPolicy.eager,
                gestureRecognizers: _allTouches,
                onPlatformViewCreated: _created,
              ),
            ),
          ),
          // VoiceOver's tabs, made by Flutter: touch exploration doesn't reach
          // a platform view over a scrolling list (flutter/flutter#194389).
          Positioned.fill(
            child: Row(
              children: [
                for (final (i, tab) in widget.tabs.indexed)
                  Expanded(
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: i == widget.index,
                      label: tab.label,
                      value: tab.badge,
                      hint: texts.tabLabel(
                        tabIndex: i + 1,
                        tabCount: widget.tabs.length,
                      ),
                      onTap: () => widget.onSelect(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
