import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show UiKitViewGestureBlockingPolicy;

import '../../../theme/app_icon.dart';
import '../../../ui/native/native_menu.dart';

/// TestFlight and debug only (`testLinesVisibleProvider`): a menu with a
/// submenu and a destructive item, which no real row has yet. Nothing it does
/// is saved. Two rows, one per way of sharing touches with the list, so one
/// round on a phone compares them (docs/NATIVE-UI.md). Remove both once stage
/// 1 is accepted. Turkish only: the owner's test, never in the App Store.
class NativeMenuTestRow extends StatefulWidget {
  const NativeMenuTestRow({super.key, required this.name, required this.policy});

  final String name;
  final UiKitViewGestureBlockingPolicy policy;

  @override
  State<NativeMenuTestRow> createState() => _NativeMenuTestRowState();
}

class _NativeMenuTestRowState extends State<NativeMenuTestRow> {
  String _last = 'Seçilmedi';

  NativeMenuItem _item(String title, {String? icon, bool destructive = false}) =>
      NativeMenuItem(
        id: title,
        title: title,
        icon: icon,
        destructive: destructive,
        selected: _last == title,
      );

  @override
  Widget build(BuildContext context) {
    return NativeMenuRow(
      divided: true,
      icon: AppIcons.info,
      title: widget.name,
      value: _last,
      gestureBlockingPolicy: widget.policy,
      sections: [
        [
          _item('Paylaş', icon: 'square.and.arrow.up'),
          NativeMenuItem(
            title: 'Sırala',
            icon: 'arrow.up.arrow.down',
            sections: [
              [_item('Tarihe göre'), _item('Ada göre')],
            ],
          ),
        ],
        [_item('Sil', icon: 'trash', destructive: true)],
      ],
      onSelected: (id) => setState(() => _last = id),
    );
  }
}
