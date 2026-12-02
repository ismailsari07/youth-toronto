import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MediaQuery, RefreshIndicator;

import '../../core/android/android_notifications.dart';
import '../../theme/app_tokens.dart';

/// Spec §7.15: pull-to-refresh on all three tab roots, with the iOS control;
/// on Android (since 1.4.1) Android's own: the spinner drops in over the
/// content, the list doesn't bounce.
/// Takes the same children a root's ListView had, so screens keep their
/// existing layout.
class RefreshableList extends StatelessWidget {
  const RefreshableList({
    super.key,
    required this.onRefresh,
    required this.padding,
    required this.children,
    this.header,
  });

  final Future<void> Function() onRefresh;
  final EdgeInsets padding;
  final List<Widget> children;

  /// Full-bleed content above [children], outside [padding] (the Prayer
  /// home's hero). The refresh spinner then sits on it, so it is drawn for
  /// a dark background.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    if (isAndroidApp) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        // Never under the status bar (the Prayer hero runs beneath it).
        edgeOffset: padding.top > MediaQuery.paddingOf(context).top
            ? padding.top
            : MediaQuery.paddingOf(context).top,
        color: context.colors.green,
        backgroundColor: context.colors.card,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (header != null)
              SliverPadding(
                padding: EdgeInsets.only(top: padding.top),
                sliver: SliverToBoxAdapter(child: header),
              ),
            SliverPadding(
              padding: header == null ? padding : padding.copyWith(top: 0),
              sliver: SliverList(delegate: SliverChildListDelegate(children)),
            ),
          ],
        ),
      );
    }
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: padding.top),
          sliver: header == null
              ? CupertinoSliverRefreshControl(onRefresh: onRefresh)
              : CupertinoTheme(
                  data: const CupertinoThemeData(brightness: Brightness.dark),
                  child: CupertinoSliverRefreshControl(onRefresh: onRefresh),
                ),
        ),
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: padding.copyWith(top: 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate(children),
          ),
        ),
      ],
    );
  }
}
