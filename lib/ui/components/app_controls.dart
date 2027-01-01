import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/formatters.dart';
import '../../theme/app_icon.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../native/native_control.dart';
import '../native/native_ui.dart';

/// Spec §4.4. UISwitch on iOS. Elsewhere drawn to the design's numbers: track
/// 51×31, knob 27 inset 2, 22 of travel, in a 51×44 hit area.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.label,
    required this.value,
    this.onChanged,
  });

  /// What a screen reader says it switches: the row's title.
  final String label;
  final bool value;

  /// Null locks it; on iOS it's then dimmed too.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Semantics(
      container: true,
      label: label,
      toggled: value,
      enabled: change != null,
      onTap: change == null ? null : () => change(!value),
      excludeSemantics: true,
      child: NativeUi.supported
          ? SizedBox(
              // iOS 26's switch; older ones are 51 wide.
              width: 63,
              height: 44,
              child: NativeControl.toggle(
                on: value,
                enabled: change != null,
                onEvent: (on) => change?.call(on! as bool),
              ),
            )
          : _drawn(context),
    );
  }

  Widget _drawn(BuildContext context) {
    return GestureDetector(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 51,
        height: 44,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: AppMotion.standard,
            width: 51,
            height: 31,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? context.colors.green : context.colors.switchTrackOff,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              curve: AppMotion.standard,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 27,
                height: 27,
                decoration: BoxDecoration(
                  color: value ? context.colors.switchKnobOn : context.colors.switchKnob,
                  shape: BoxShape.circle,
                  boxShadow: context.shadows.switchKnob,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Spec §4.5. UISegmentedControl on iOS. Elsewhere a full-width track 40 tall, radius 11, white thumb with a shadow.
class AppSegmented extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    if (!NativeUi.supported) return _drawn(context);
    return SizedBox(
      height: 40,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          NativeControl.segmented(
            labels: labels,
            index: index,
            onEvent: (i) => onChanged(i! as int),
          ),
          // VoiceOver's segments (flutter/flutter#194389).
          Row(
            children: [
              for (final (i, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    container: true,
                    button: true,
                    selected: i == index,
                    label: label,
                    onTap: () => onChanged(i),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _drawn(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final segmentWidth = (constraints.maxWidth - 4) / labels.length;
        return Container(
          height: 40,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: context.colors.segmentTrack,
            borderRadius: BorderRadius.circular(AppRadius.segmentOuter),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                left: segmentWidth * index,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: context.colors.segmentThumb,
                    borderRadius: BorderRadius.circular(AppRadius.segmentThumb),
                    boxShadow: context.shadows.segmentThumb,
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onChanged(i),
                        behavior: HitTestBehavior.opaque,
                        child: Center(
                          // One line always: a long label or large text
                          // shrinks to fit rather than wrapping out of the bar.
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                style: i == index
                                    ? AppText.segment.c(context.colors.ink)
                                    : AppText.segment
                                        .copyWith(fontWeight: FontWeight.w500)
                                        .c(context.colors.ink2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Spec §4.6, list variant: 58×64, radius 16, weekday / day / month stacked.
class DateBadge extends StatelessWidget {
  const DateBadge({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 64,
      decoration: BoxDecoration(
        color: context.colors.greenTint,
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            badgeWeekday(context.l10n, date),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ).c(context.colors.green),
          ),
          Text(
            '${date.day}',
            style: const TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
              height: 1.15,
            ).c(context.colors.greenDark),
          ),
          Text(
            badgeMonth(context.l10n, date),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ).c(context.colors.ink2),
          ),
        ],
      ),
    );
  }
}

/// Spec §4.6, photo variant: white, radius 14, sits over the photo band.
class DateBadgeOnPhoto extends StatelessWidget {
  const DateBadgeOnPhoto({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
      decoration: BoxDecoration(
        color: context.colors.raised,
        borderRadius: BorderRadius.circular(AppRadius.dateBadgeOnPhoto),
        boxShadow: context.shadows.badgeOnPhoto,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            badgeWeekday(context.l10n, date),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ).c(context.colors.green),
          ),
          Text(
            '${date.day}',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
              height: 1.2,
            ).c(context.colors.greenDark),
          ),
          Text(
            badgeMonth(context.l10n, date),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ).c(context.colors.ink2),
          ),
        ],
      ),
    );
  }
}

/// A recurring event's left element: a light 40×40 greenTint circle with the
/// event's category icon in green, plus a small repeat mark on its
/// bottom-right corner so the card still reads as recurring at a glance.
/// It sits centred in the date tile's 58×64 footprint, so one-off and
/// recurring cards keep their text columns aligned.
///
/// [onPhoto] is the variant over a photo band: a white circle (which holds
/// up against any photograph) with a soft shadow, and no footprint box.
/// [spokenLabel] ("Repeats weekly") is what screen readers announce.
class RecurringBadge extends StatelessWidget {
  const RecurringBadge({
    super.key,
    required this.icon,
    required this.spokenLabel,
    this.onPhoto = false,
  });

  final String icon;
  final String spokenLabel;
  final bool onPhoto;

  static const _size = 40.0;
  static const _markSize = 17.0;

  @override
  Widget build(BuildContext context) {
    final circle = SizedBox(
      width: _size + 4,
      height: _size + 4,
      child: Stack(
        children: [
          Container(
            width: _size,
            height: _size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: onPhoto ? context.colors.raised : context.colors.iconCircle,
              shape: BoxShape.circle,
              boxShadow: onPhoto ? context.shadows.badgeOnPhoto : null,
            ),
            child: AppIcon(icon, size: 19, color: context.colors.selected),
          ),
          // The repeat mark: white ring so it separates from the circle.
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: _markSize,
              height: _markSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.green,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.card, width: 1.5),
              ),
              child: AppIcon(
                AppIcons.repeat,
                size: 10,
                color: context.colors.onGreen,
              ),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: spokenLabel,
      excludeSemantics: true,
      child: onPhoto
          ? circle
          : SizedBox(width: 58, height: 64, child: Center(child: circle)),
    );
  }
}

/// Small pill label: `NEXT PRAYER`, `NOW`, `3 days`, `New`.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.fill,
    this.textColor,
    this.height = 17,
    this.fontSize = 9,
    this.letterSpacing = 0.7,
    this.horizontalPadding = 7,
  });

  final String label;
  final Color? fill;
  final Color? textColor;
  final double height;
  final double fontSize;
  final double letterSpacing;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: fill ?? context.colors.green,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: letterSpacing,
        ).c(textColor ?? context.colors.onGreen),
      ),
    );
  }
}
