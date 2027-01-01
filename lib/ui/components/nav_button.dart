import 'package:flutter/material.dart';

import '../native/native_control.dart';
import '../native/native_ui.dart';

/// A round button at the top of a pushed page: iOS's own (glass from iOS 26),
/// or [child] elsewhere.
class NavButton extends StatelessWidget {
  const NavButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onTap,
    required this.child,
  });

  static const backSymbol = 'chevron.backward';
  static const shareSymbol = 'square.and.arrow.up';
  static const size = 44.0;

  /// An SF Symbol.
  final String symbol;

  /// For screen readers.
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: NativeUi.supported
            ? NativeControl.button(symbol: symbol, onEvent: (_) => onTap())
            : child,
      ),
    );
  }
}
