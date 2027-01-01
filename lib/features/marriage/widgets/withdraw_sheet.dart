import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../theme/app_icon.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../../../ui/components/app_buttons.dart';
import '../../../ui/components/app_sheet.dart';
import '../../../ui/native/native_sheet.dart';
import '../../../ui/native/native_ui.dart';
import '../data/marriage_service.dart';

/// Spec §8a screen 7. Shows the sheet and, if the member confirms, withdraws
/// (files first, then the row). Resolves true once everything is deleted;
/// false if they kept their application.
Future<bool> showWithdrawSheet(BuildContext context) async {
  if (NativeUi.supported) {
    try {
      return await _showNative(context.l10n) ?? false;
    } catch (_) {
      // iOS couldn't show its sheet: ours asks.
      if (!context.mounted) return false;
    }
  }
  final withdrawn = await showAppSheet<bool>(
    context: context,
    builder: (_) => const _WithdrawSheet(),
  );
  return withdrawn ?? false;
}

Future<bool?> _showNative(AppLocalizations l) {
  SheetSpec spec({bool busy = false, MarriageFailure? error}) => SheetSpec(
        icon: 'trash',
        danger: true,
        heading: l.withdrawSheetTitle,
        message: l.withdrawSheetBody,
        error: error?.message(l),
        // No way out halfway through deleting.
        dismissible: !busy,
        actions: [
          SheetAction(
            id: 'withdraw',
            title: busy ? l.withdrawing : l.withdrawConfirm,
            style: SheetActionStyle.destructive,
            enabled: !busy,
            busy: busy,
          ),
          SheetAction(
            id: 'keep',
            title: l.withdrawKeep,
            style: SheetActionStyle.secondary,
            enabled: !busy,
          ),
        ],
      );

  var busy = false;
  return NativeSheet.show<bool>(
    spec(),
    onEvent: (sheet, id, _) async {
      if (busy) return;
      if (id != 'withdraw') return sheet.close(false);
      busy = true;
      sheet.update(spec(busy: true));
      try {
        await MarriageService.withdraw();
        sheet.close(true);
      } on MarriageException catch (e) {
        busy = false;
        sheet.update(spec(error: e.failure));
      } catch (_) {
        // Anything else must not leave the sheet locked.
        busy = false;
        sheet.update(spec(error: MarriageFailure.withdrawFailed));
      }
    },
  );
}

class _WithdrawSheet extends StatefulWidget {
  const _WithdrawSheet();

  @override
  State<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<_WithdrawSheet> {
  bool _busy = false;
  MarriageFailure? _error;

  Future<void> _withdraw() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MarriageService.withdraw();
      if (mounted) Navigator.of(context).pop(true);
    } on MarriageException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final error = _error;
    return PopScope(
      // Don't let a swipe dismiss the sheet halfway through deleting.
      canPop: !_busy,
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: context.colors.grabber,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.colors.dangerTint,
                  shape: BoxShape.circle,
                ),
                child: AppIcon(
                  AppIcons.trash,
                  size: 24,
                  color: context.colors.danger,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l.withdrawSheetTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)
                    .c(context.colors.ink),
              ),
              const SizedBox(height: 8),
              Text(
                l.withdrawSheetBody,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14.5, height: 1.45)
                    .c(context.colors.ink2),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error.message(l),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5).c(context.colors.danger),
                ),
              ],
              const SizedBox(height: 22),
              Opacity(
                opacity: _busy ? 0.55 : 1,
                child: DestructiveButton(
                  label: _busy ? l.withdrawing : l.withdrawConfirm,
                  onTap: _busy ? null : _withdraw,
                ),
              ),
              const SizedBox(height: 10),
              GhostButton(
                label: l.withdrawKeep,
                height: 46,
                onTap: _busy ? null : () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
