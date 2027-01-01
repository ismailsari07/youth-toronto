import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/content/content_bundle.dart';
import '../../../core/event_schedule.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/formatters.dart';
import '../../../shared/providers/content_provider.dart';
import '../../../shared/providers/prayer_provider.dart';
import '../../../theme/app_icon.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../../../ui/components/app_buttons.dart';
import '../../../ui/components/app_card.dart';
import '../../../ui/components/app_row.dart';
import '../../../ui/components/app_scaffolding.dart';
import '../../../ui/components/event_card.dart';
import '../../../ui/components/motion.dart';
import '../../../shared/providers/registration_provider.dart';
import '../../push/push_widgets.dart';
import '../../registration/event_registration_section.dart';
import '../widgets/event_contribution_card.dart';

/// Spec §7.6. Pushed onto the root navigator, so the tab bar is not shown and
/// the sticky bar owns the bottom of the screen.
///
/// Registration: an event with a form registers in the app (pape-admin
/// CLAUDE.md §10; the section and bottom bar come from
/// event_registration_section.dart). Otherwise the mosque may publish a link
/// and we open it in the browser. There is no attendance count.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.upcoming});

  final UpcomingEvent upcoming;

  static String? _blankToNull(String? s) {
    final v = s?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      /* the button simply does nothing rather than crashing */
    }
  }

  Future<void> _share(AppLocalizations l, WidgetRef ref) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: eventShareText(l, upcoming, ref.read(contentProvider)),
          subject: upcoming.event.title,
        ),
      );
    } catch (_) {
      /* share sheet unavailable */
    }
  }

  /// Spec §7.3, detail: for a recurring programme a repeat row, the time row
  /// and a "Next session" row; for a one-off, its date and time. A
  /// prayer-linked session's time row names the prayer, and says roughly
  /// when it begins only if that day's prayer times are known.
  List<Widget> _whenRows(AppLocalizations l, WidgetRef ref) {
    final event = upcoming.event;
    final start = upcoming.startsAt;
    final prayer = event.startsAfterPrayer;
    final repeats = event.repeats;

    Widget? prayerRow({required bool divided}) {
      if (prayer == null) return null;
      final estimate = prayerLinkedEstimate(
        prayerKey: prayer,
        day: DateTime(start.year, start.month, start.day),
        cache: ref.watch(prayerProvider).valueOrNull,
      );
      return AppListRow(
        divided: divided,
        icon: AppIcons.forPrayer(prayerName(prayer)),
        title: l.afterPrayerTitle(prayer),
        subtitle: estimate == null
            ? l.beginsAfterJamaah
            : l.beginsAboutOn(
                l.beginsAfterJamaah,
                eventTime(l, estimate),
                dayMonthLong(l, start),
              ),
      );
    }

    if (repeats.isRecurring) {
      final (cadence, kind) = recurrenceRow(l, repeats, start);
      return [
        AppListRow(icon: AppIcons.repeat, title: cadence, subtitle: kind),
        prayerRow(divided: true) ??
            AppListRow(
              divided: true,
              icon: AppIcons.clock,
              title: eventTime(l, start),
              subtitle: l.startTime,
            ),
        AppListRow(
          divided: true,
          icon: AppIcons.calendar,
          title: l.nextSession,
          subtitle: longDate(l, start),
        ),
      ];
    }
    return [
      if (prayer == null)
        AppListRow(
          icon: AppIcons.clock,
          title: longDate(l, start),
          subtitle: eventTime(l, start),
        )
      else ...[
        AppListRow(
          icon: AppIcons.calendar,
          title: longDate(l, start),
          subtitle: l.date,
        ),
        prayerRow(divided: true)!,
      ],
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = upcoming.event;
    final recurring = event.repeats.isRecurring;
    final imageUrl = event.imageUrl;
    final registration = event.registrationUri;
    final description = event.description;
    final location = event.location;
    final mosque = ref.watch(contentProvider.select((c) => c.mosque));
    final l = context.l10n;
    final form = event.hasForm;
    final regState = form ? ref.watch(registrationStateProvider(event.id)) : null;
    final hasBar = form ? RegistrationBar.shown(regState!) : registration != null;

    return Scaffold(
      backgroundColor: context.colors.ground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlainNavBar(
            eyebrow: eventEyebrow(l, event.repeats),
            title: event.title,
            subtitle: recurring
                ? '${recurrenceWhen(l, event.repeats, upcoming.startsAt)} · '
                    '${nextShort(l, upcoming.startsAt)}'
                : nextSessionLine(l, upcoming),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                AppSpace.pageGutter,
                18,
                AppSpace.pageGutter,
                hasBar ? 140 : 40,
              ),
              children: [
                AppCard(
                  grouped: true,
                  child: imageUrl == null
                      ? const SizedBox(
                          height: 180,
                          child: PhotoBandFallback(),
                        )
                      : PhotoBand(url: imageUrl, height: 180),
                ),
                const SizedBox(height: AppSpace.cardGap),
                GroupedRows(
                  rows: [
                    ..._whenRows(l, ref),
                    if (location != null && location.trim().isNotEmpty)
                      AppListRow(
                        divided: true,
                        icon: AppIcons.pin,
                        title: location,
                        subtitle: mosque.addressLine,
                        trailing: Pressable(
                          onTap: () => _open(mosque.mapsUri),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 4,
                            ),
                            child: Text(
                              l.map,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ).c(context.colors.green),
                            ),
                          ),
                        ),
                      ),
                    AppListRow(
                      divided: true,
                      icon: AppIcons.users,
                      title: event.isFree
                          ? l.freeToAttend
                          : (event.price ?? l.ticketed),
                      subtitle: l.everyoneWelcome,
                    ),
                    // No registration link: a drop-in session. (A weekly
                    // reminder action is a later task, so there is no
                    // sticky button in this case.)
                    if (registration == null && !form)
                      AppListRow(
                        divided: true,
                        icon: AppIcons.check,
                        title: l.dropIn,
                      ),
                  ],
                ),
                if (form) EventRegistrationSection(upcoming: upcoming),
                EventNotifyCard(
                  eventId: event.id,
                  locked: regState?.valueOrNull?.registered ?? false,
                ),
                if (description != null && description.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpace.cardGapWide),
                  SectionHeader(title: l.aboutThisEvent),
                  const SizedBox(height: AppSpace.sectionHeaderGap),
                  AppCard(
                    padding: const EdgeInsets.all(AppSpace.cardPadding),
                    child: Text(
                      description,
                      style: AppText.body.c(context.colors.ink2),
                    ),
                  ),
                ],
                if (event.hasContribution) ...[
                  const SizedBox(height: AppSpace.cardGapWide),
                  EventContributionCard(
                    heading: event.contributionHeading!.trim(),
                    text: _blankToNull(event.contributionText),
                    phone: event.contributionPhone!.trim(),
                    name: _blankToNull(event.contributionName),
                    onCall: () => _open(telUri(event.contributionPhone!)),
                  ),
                ],
                const SizedBox(height: AppSpace.cardGapWide),
                GroupedRows(
                  rows: [
                    AppListRow(
                      icon: AppIcons.phone,
                      title: l.questions,
                      subtitle: l.callTheOffice,
                      trailing: const RowChevron(),
                      onTap: () => _open(mosque.phoneUri),
                    ),
                    AppListRow(
                      divided: true,
                      icon: AppIcons.share,
                      title: l.shareThisEvent,
                      trailing: const RowChevron(),
                      onTap: () => _share(l, ref),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: form
          ? RegistrationBar(upcoming: upcoming)
          : registration == null
          ? null
          : StickyBottomBar(
              child: PrimaryButton(
                label: event.isFree ? l.registerFree : l.register,
                onTap: () => _open(registration.toString()),
              ),
            ),
    );
  }
}
