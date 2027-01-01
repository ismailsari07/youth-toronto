import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/eid.dart';
import '../../../core/feature_flags.dart';
import '../../../core/models.dart';
import '../../../core/mosque_time.dart';
import '../../../core/prayer_utils.dart';
import '../../../core/prayer_refresh.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/formatters.dart';
import '../../../shared/providers/content_provider.dart';
import '../../../shared/providers/mosque_news_provider.dart';
import '../../../shared/providers/prayer_provider.dart';
import '../../../theme/app_icon.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../../../ui/components/app_buttons.dart';
import '../../../ui/components/app_card.dart';
import '../../../ui/components/app_row.dart';
import '../../../ui/components/app_scaffolding.dart';
import '../../../ui/components/app_tab_bar.dart';
import '../../../ui/components/emergency_banner.dart';
import '../../../ui/components/moon_countdown_card.dart';
import '../../../ui/components/motion.dart';
import '../../../ui/components/refreshable.dart';
import '../../../ui/components/stagger.dart';
import 'monthly_times_screen.dart';
import '../widgets/community_section.dart';
import '../widgets/news_rail.dart';
import '../widgets/hero_identity_row.dart';
import '../widgets/reminders_sheet.dart';

/// Spec §7.1 — the Prayer tab root: today's whole list. Other days are in
/// [MonthlyTimesScreen], from the row under the times.
class PrayerHomeScreen extends ConsumerStatefulWidget {
  const PrayerHomeScreen({super.key});

  @override
  ConsumerState<PrayerHomeScreen> createState() => _PrayerHomeScreenState();
}

class _PrayerHomeScreenState extends ConsumerState<PrayerHomeScreen> {
  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      /* nothing to do: the row simply does not navigate */
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(prayerProvider);
    final payload = async.valueOrNull;
    final loading = async.isLoading && payload == null;
    final l = context.l10n;

    return RefreshableList(
      onRefresh: () async {
        ref.invalidate(prayerProvider);
        ref.invalidate(mosqueNewsProvider);
        // The panel's content too, so a new banner shows on a pull.
        ref.read(contentProvider.notifier).refresh(force: true);
        await ref.read(prayerProvider.future);
        // Reminders and the home-screen widget pick up corrected times too.
        prayerRefresh();
      },
      padding: EdgeInsets.fromLTRB(
        AppSpace.pageGutter,
        0,
        AppSpace.pageGutter,
        tabBottomInset(context),
      ),
      // The tab's entrance cascade, top to bottom: the hero (who we are,
      // the date and the moon), the emergency banner, the news, the Community
      // section, the times, the occasion card, the mosque card.
      // The hero runs under the status bar, which keeps light icons over it
      // in both modes.
      header: StaggerItem(
        index: 0,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: statusBarOver(Brightness.dark),
          child: MoonCountdownCard(
            // Failed (not loading): an empty day, so the hero says the
            // times are unavailable instead of shimmering forever.
            prayers: payload?.dailyPrayerTimes ?? (loading ? null : const []),
            header: _header(payload, loading),
          ),
        ),
      ),
      children: [
        const StaggerItem(index: 0, child: EmergencyBanner()),
        // Hides when there's no news; brings its own top gap, as below.
        const StaggerItem(index: 1, child: NewsRail()),
        // Next event and latest announcement; brings its own top gap and
        // hides entirely when there is nothing to show.
        const StaggerItem(index: 1, child: CommunitySection()),
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: l.todayAtTheMosque,
                trailingText: l.athanIqamah,
              ),
              const SizedBox(height: AppSpace.sectionHeaderGap),
              // Shimmer rows, the real rows and the failure card cross-fade,
              // and the card eases to its new height.
              FadeSwitch(
                animateSize: true,
                child: KeyedSubtree(
                  key: ValueKey(
                    payload != null ? 'times' : loading ? 'loading' : 'failed',
                  ),
                  child: _timesCard(payload, loading),
                ),
              ),
              const SizedBox(height: AppSpace.cardGap),
              // No title: the monthly table and the reminders, in every
              // state, so they stay reachable when today's times fail.
              _linksCard(),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(index: 3, child: _occasionCard(payload)),
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(index: 4, child: _mosqueCard()),
      ],
    );
  }

  /// Who we are, then today, at the top of the hero. Row 1: [HeroIdentityRow]
  /// (the brand, the Donate pill, the reminders bell while reminders are on).
  /// Row 2: the Gregorian date and the Hijri date in a pill, on one line.
  Widget _header(PrayerCachePayload? payload, bool loading) {
    final l = context.l10n;
    final colors = context.colors;
    final hijri = hijriTitle(l, payload?.hijriDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HeroIdentityRow(),
        const SizedBox(height: 16),
        // Always one line, so the moon sits at the same height in every
        // language: the date keeps 20pt when it fits and only shrinks (to
        // about 17-18pt for French or long English dates) when it doesn't.
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  gregorianTitle(l, payload?.gregorianDate) ?? todayTitle(l),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ).c(colors.onHero),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FadeSwitch(
              alignment: AlignmentDirectional.centerEnd,
              child: loading
                  ? const Shimmer(
                      key: ValueKey('loading'),
                      width: 120,
                      height: 26,
                      radius: AppRadius.pill,
                      onDark: true,
                    )
                  : hijri != null
                      ? _HijriPill(hijri, key: const ValueKey('hijri'))
                      : const SizedBox.shrink(key: ValueKey('none')),
            ),
          ],
        ),
      ],
    );
  }

  /// Spec §7.1 step 4, and §7.1b for the shimmer variant.
  Widget _timesCard(PrayerCachePayload? payload, bool loading) {
    final l = context.l10n;
    if (payload == null && !loading) {
      // Spec §7.15: an inline failure with a way out, never a blank screen.
      return AppCard(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.timesUnavailableTitle,
              style: AppText.cardTitle.c(context.colors.ink),
            ),
            const SizedBox(height: 6),
            Text(
              kPrayerRemindersEnabled
                  ? l.timesUnavailableBody
                  : l.timesUnavailableShortBody,
              style: const TextStyle(fontSize: 13.5, height: 1.45)
                  .c(context.colors.ink2),
            ),
            const SizedBox(height: 16),
            GhostButton(
              label: l.tryAgain,
              onTap: () => ref.invalidate(prayerProvider),
            ),
          ],
        ),
      );
    }
    if (payload == null) {
      return GroupedRows(
        rows: [
          for (var i = 0; i < 6; i++)
            AppListRow(
              divided: i > 0,
              title: '',
              leading: const Shimmer(width: 38, height: 38, radius: 19),
              trailing: const Shimmer(width: 64, height: 18),
            ),
        ],
      );
    }

    final prayers = payload.dailyPrayerTimes;
    // The prayer time we are in now (Sunrise from sunrise until Dhuhr).
    final current = currentTimetableRow(prayers);
    final rows = <Widget>[];

    for (var i = 0; i < prayers.length; i++) {
      final p = prayers[i];
      final isCurrent = p.name == current;
      final isSunrise = p.name == 'Sunrise';
      final past = _isPast(p);

      rows.add(
        AppListRow(
          divided: i > 0,
          icon: AppIcons.forPrayer(p.name),
          tone: isSunrise ? RowTone.blue : RowTone.neutral,
          iconFill: isCurrent ? context.colors.iconCircleActive : null,
          iconGlyph: isCurrent
              ? context.colors.selectedDark
              : isSunrise
                  ? context.colors.sunriseIcon
                  : context.colors.mutedIcon,
          background: isCurrent ? context.colors.greenRowBg : null,
          title: prayerLabel(l, p.name),
          titleStyle: isCurrent
              ? AppText.prayerName
                  .copyWith(fontWeight: FontWeight.w700)
                  .c(context.colors.selectedDeep)
              : AppText.prayerName.c(past ? context.colors.ink2 : context.colors.ink),
          subtitle: isSunrise
              ? l.fajrWindowCloses
              : l.athanAt(prayerClockText(l, p.name, p.time)),
          subtitleStyle: AppText.caption.c(
            isCurrent ? context.colors.selectedCaption : context.colors.ink3,
          ),
          trailing: _trailing(p, isCurrent),
        ),
      );
    }

    return GroupedRows(rows: rows);
  }

  /// Under the times: the monthly table (its own screen) and the reminders
  /// (the same sheet as everywhere else).
  Widget _linksCard() => GroupedRows(
        key: const ValueKey('prayer-links'),
        rows: [
          AppListRow(
            icon: AppIcons.calendar,
            title: context.l10n.monthlyTimes,
            trailing: const RowChevron(),
            onTap: () => context.push('/prayer/monthly'),
          ),
          if (kPrayerRemindersEnabled)
            const RemindersRow(divided: true),
        ],
      );

  Widget _trailing(DailyPrayerItem p, bool isCurrent) {
    final iqamah = p.iqamah;
    if (iqamah == null) {
      return Text(
        prayerClockText(context.l10n, p.name, p.time),
        style: isCurrent
            ? AppText.iqamahValue
                .copyWith(fontWeight: FontWeight.w700)
                .c(context.colors.selectedDeep)
            : AppText.iqamahValue.c(context.colors.ink2),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.iqamah,
          style: AppText.iqamahLabel
              .c(isCurrent ? context.colors.selectedLabel : context.colors.ink4),
        ),
        Text(
          prayerClockText(context.l10n, p.name, iqamah),
          style: isCurrent
              ? AppText.iqamahValue
                  .copyWith(fontWeight: FontWeight.w700)
                  .c(context.colors.selectedDeep)
              : AppText.iqamahValue.c(context.colors.ink),
        ),
      ],
    );
  }

  bool _isPast(DailyPrayerItem p) {
    final now = mosqueNow();
    final moment =
        prayerMoment(DateTime(now.year, now.month, now.day), p.name, p.time);
    return moment != null && moment.isBefore(now);
  }

  /// Gold is reserved for Jumu'ah and Eid (spec §0). Eid replaces Jumu'ah when
  /// its date is near.
  Widget _occasionCard(PrayerCachePayload? payload) {
    final l = context.l10n;
    final eid = _upcomingEid(payload?.eidPrayerTimes);
    if (eid != null) {
      final name = eid.fitr ? l.eidFitr : l.eidAdha;
      return _goldCard(
        title: '$name · ${longDate(l, eid.date)}',
        subtitle: l.eidTimes(eid.first, eid.second),
      );
    }
    final jumaa = payload?.jumaaPrayerTime;
    return _goldCard(
      title: l.jumuah,
      // Only what the data actually carries: there is no khutbah time in
      // prayer_cache, so none is shown.
      subtitle: jumaa == null
          ? l.jumuahEveryFriday
          : l.salahAt(prayerClockText(l, 'Dhuhr', jumaa)),
    );
  }

  Widget _goldCard({required String title, required String subtitle}) {
    return AppCard(
      radius: AppRadius.listCard,
      color: context.colors.goldBg,
      border: Border.all(color: context.colors.goldBorder),
      shadow: context.shadows.gold,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
      child: Row(
        children: [
          const IconBubble(
            icon: AppIcons.mosque,
            tone: RowTone.gold,
            size: 42,
            iconSize: 22,
          ),
          const SizedBox(width: AppSpace.rowGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.rowTitle
                      .copyWith(fontWeight: FontWeight.w700)
                      .c(context.colors.goldText),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)
                      .c(context.colors.goldTextSoft),
                ),
              ],
            ),
          ),
          RowChevron(color: context.colors.goldChevron, size: 18),
        ],
      ),
    );
  }

  /// The Eid that falls within the next week, if any.
  ///
  /// NOTE: `eidPrayerTimes.date` arrives as a Turkish string from the upstream
  /// Diyanet feed ("20 Mart 2026 Cuma"), so this parse is deliberately
  /// defensive — an unparseable date simply leaves the Jumu'ah card in place.
  /// The parsed date is shown, formatted for the app's language.
  ({bool fitr, DateTime date, String first, String second})? _upcomingEid(
    EidPrayerTimes? eid,
  ) {
    if (eid == null) return null;
    for (final entry in [(true, eid.eidFitr), (false, eid.eidAdha)]) {
      final date = parseEidDate(entry.$2.date);
      if (date == null) continue;
      final now = mosqueNow();
      final days = date.difference(DateTime(now.year, now.month, now.day)).inDays;
      if (days >= 0 && days <= 7) {
        return (
          fitr: entry.$1,
          date: date,
          first: entry.$2.firstIqamah,
          second: entry.$2.secondIqamah,
        );
      }
    }
    return null;
  }

  /// Spec §7.1 step 8.
  Widget _mosqueCard() {
    final l = context.l10n;
    final mosque = ref.watch(contentProvider.select((c) => c.mosque));
    return AppCard(
      radius: AppRadius.listCard,
      grouped: true,
      child: Column(
        children: [
          AppListRow(
            icon: AppIcons.pin,
            title: mosque.name,
            subtitle: '${mosque.street}, ${mosque.city}',
            trailing: const RowChevron(),
            onTap: () => context.push('/profile/mosque'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Row(
              children: [
                Expanded(
                  child: GhostButton(
                    label: l.directions,
                    icon: AppIcons.navigate,
                    color: context.colors.selectedDark,
                    onTap: () => _open(mosque.mapsUri),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GhostButton(
                    label: l.callOffice,
                    icon: AppIcons.phone,
                    color: context.colors.selectedDark,
                    onTap: () => _open(mosque.phoneUri),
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

class _HijriPill extends StatelessWidget {
  const _HijriPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: context.colors.heroPillBg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      // Hugs the text: centred vertically without taking the full width.
      child: Center(
        widthFactor: 1,
        child: Text(
          text,
          maxLines: 1,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)
              .c(context.colors.onHero),
        ),
      ),
    );
  }
}
