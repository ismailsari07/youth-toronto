import 'package:flutter/material.dart';

import '../../theme/app_icon.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../native/native_tab_bar.dart';
import '../native/native_ui.dart';

class AppTab {
  const AppTab({
    required this.icon,
    required this.symbol,
    required this.label,
    this.badge,
  });

  /// The mosque, from ios/Runner/Assets.xcassets: no SF Symbol draws one.
  static const mosqueSymbol = 'TabMosque';

  /// One of [AppIcons], on Android.
  final String icon;

  /// On iOS: an SF Symbol, or an image of ours.
  final String symbol;
  final String label;

  /// Shows the unread dot; the text is what a screen reader says for it.
  final String? badge;
}

/// The tabs: UIKit's tab bar on iOS, Material's opaque one elsewhere. Use with
/// `Scaffold(extendBody: true)` and [tabBottomInset] on every scroll view.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<AppTab> tabs;
  final int index;

  /// Also called for the tab that is open.
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (NativeUi.supported) {
      return NativeTabBar(tabs: tabs, index: index, onSelect: onSelect);
    }
    final c = context.colors;
    Widget icon(AppTab tab, Color color) {
      final icon = AppIcon(tab.icon, size: 23, color: color);
      if (tab.badge == null) return icon;
      return Semantics(
        label: tab.badge,
        child: Badge(backgroundColor: c.unreadDot, child: icon),
      );
    }

    return NavigationBarTheme(
      data: NavigationBarThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppText.tabLabelActive.c(c.selected)
              : AppText.tabLabelIdle.c(c.tabInactive),
        ),
      ),
      child: NavigationBar(
        height: 64,
        elevation: 0,
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.greenTintStrong,
        selectedIndex: index,
        onDestinationSelected: onSelect,
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: icon(tab, c.tabInactive),
              selectedIcon: icon(tab, c.selected),
              label: tab.label,
              tooltip: '',
            ),
        ],
      ),
    );
  }
}

/// The space under a tab's last card: the bar, as the shell's scaffold reports
/// it, and a gap.
double tabBottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + AppSpace.cardGapWide;
