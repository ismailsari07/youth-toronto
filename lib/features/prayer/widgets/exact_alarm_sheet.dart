import 'package:flutter/material.dart';

import '../../../core/android/android_notifications.dart';
import '../../../l10n/l10n.dart';
import '../../../theme/app_icon.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../../../ui/components/app_buttons.dart';
import '../../../ui/components/app_sheet.dart';

/// Android only: why prayer notifications need "Alarms & reminders", before
/// Android's own switch opens. Shown from the reminders sheet when the member
/// turns notifications on without it, or taps the note's "Allow". Only
/// "Continue" leads to Android's page; the answer is read when the member
/// comes back (the reminders sheet checks on resume, the app resyncs).
Future<void> showExactAlarmSheet(BuildContext context) async {
  final allow = await showAppSheet<bool>(
    context: context,
    builder: (_) => const ExactAlarmSheet(),
  );
  if (allow == true) await AndroidNotifications.requestExactAlarms();
}

class ExactAlarmSheet extends StatelessWidget {
  const ExactAlarmSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.ground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: context.colors.grabber,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.colors.iconCircle,
                    shape: BoxShape.circle,
                  ),
                  child: AppIcon(
                    AppIcons.clock,
                    size: 32,
                    color: context.colors.selected,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l.androidExactAlarmTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)
                    .c(context.colors.ink),
              ),
              const SizedBox(height: 8),
              Text(
                l.androidExactAlarmReason,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, height: 1.45)
                    .c(context.colors.ink3),
              ),
              const SizedBox(height: 10),
              Text(
                l.androidExactAlarmSteps,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, height: 1.45)
                    .c(context.colors.ink2),
              ),
              const SizedBox(height: 22),
              PrimaryButton(
                label: l.continueButton,
                onTap: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 10),
              GhostButton(
                label: l.pushPromptLater,
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
