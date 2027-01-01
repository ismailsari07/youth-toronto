import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show UiKitViewGestureBlockingPolicy;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/content/content_bundle.dart';
import '../../../core/feature_flags.dart';
import '../../../core/social_auth.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/formatters.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/providers/content_provider.dart';
import '../../prayer/widgets/reminders_sheet.dart';
import '../../../theme/app_icon.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../../../ui/components/app_buttons.dart';
import '../../../ui/components/app_card.dart';
import '../../../ui/components/app_row.dart';
import '../../../ui/components/app_scaffolding.dart';
import '../../../ui/components/motion.dart';
import '../../../ui/components/refreshable.dart';
import '../../../ui/components/stagger.dart';
import '../../donations/donate_sheet.dart';
import '../../marriage/data/marriage_application.dart';
import '../../marriage/marriage_provider.dart';
import '../../marriage/marriage_routes.dart';
import '../../marriage/widgets/marriage_widgets.dart';
import '../widgets/about_sheet.dart';
import '../../../shared/providers/reminders_provider.dart';
import '../../../ui/native/native_ui.dart';
import '../widgets/add_name_sheet.dart';
import '../widgets/appearance_sheet.dart';
import '../widgets/language_sheet.dart';
import '../widgets/native_menu_test_rows.dart';

/// Spec §7.9. Never empty: settings exist whether or not anyone is signed in.
class ProfileRootScreen extends ConsumerStatefulWidget {
  const ProfileRootScreen({super.key});

  @override
  ConsumerState<ProfileRootScreen> createState() => _ProfileRootScreenState();
}

class _ProfileRootScreenState extends ConsumerState<ProfileRootScreen> {
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final services = ref.watch(contentProvider).visibleServices;
    final version = ref.watch(appVersionProvider);
    final testMenus = NativeUi.supported &&
        (ref.watch(testLinesVisibleProvider).valueOrNull ?? false);
    final l = context.l10n;

    return RefreshableList(
      onRefresh: () async {
        ref.invalidate(userProfileProvider);
        ref.invalidate(myApplicationProvider);
        await ref.read(userProfileProvider.future);
      },
      padding: EdgeInsets.fromLTRB(
        AppSpace.pageGutter,
        topInset(context),
        AppSpace.pageGutter,
        AppSpace.scrollBottomInset,
      ),
      // The tab's entrance cascade: header, mosque services, your
      // details, settings, the mosque and about rows, the footnote.
      children: [
        StaggerItem(
          index: 0,
          child: GradientTabHeader(
            title: l.tabProfile,
            // The name and "member since" fade in when the profile arrives.
            row: FadeSwitch(
              child: KeyedSubtree(
                key: ValueKey((user?.id, profile == null)),
                child: user == null
                    ? _signedOutRow(l)
                    : _identityRow(l, user, profile),
              ),
            ),
            footer: user != null
                ? null
                : Column(
                    children: [
                      PrimaryOnGradientButton(
                        label: l.signIn,
                        onTap: () => context.push('/profile/sign-in'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedOnGradientButton(
                        label: l.createAccount,
                        onTap: () => context.push('/profile/sign-up'),
                      ),
                    ],
                  ),
          ),
        ),
        // The panel's services in its order; marriage and burial open their
        // own screens. Donate always closes the list, so it never hides.
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(
          index: 1,
          child: SectionHeader(title: l.mosqueServices),
        ),
        const SizedBox(height: AppSpace.sectionHeaderGap),
        StaggerItem(
          index: 1,
          child: GroupedRows(
            rows: [
              for (final (i, service) in services.indexed)
                _serviceRow(
                  l,
                  service,
                  divided: i > 0,
                  signedIn: user != null,
                ),
              AppListRow(
                divided: services.isNotEmpty,
                icon: AppIcons.heart,
                title: l.donation,
                subtitle: l.donateRowSubtitle,
                trailing: const RowChevron(),
                onTap: () => showDonateSheet(context),
              ),
            ],
          ),
        ),
        if (user != null) ...[
          const SizedBox(height: AppSpace.cardGapWide),
          StaggerItem(
            index: 2,
            child: SectionHeader(title: l.yourDetails),
          ),
          const SizedBox(height: AppSpace.sectionHeaderGap),
          StaggerItem(
            index: 2,
            child: _detailsCard(l, user, profile),
          ),
        ],
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(
          index: 3,
          child: SectionHeader(title: l.settings),
        ),
        const SizedBox(height: AppSpace.sectionHeaderGap),
        StaggerItem(
          index: 3,
          child: GroupedRows(
            rows: [
              if (kPrayerRemindersEnabled) const RemindersRow(),
              const LanguageRow(divided: kPrayerRemindersEnabled),
              const AppearanceRow(divided: true),
              // TestFlight and debug only, never the App Store.
              if (testMenus) ...const [
                NativeMenuTestRow(
                  name: 'Menü testi A',
                  policy: UiKitViewGestureBlockingPolicy.eager,
                ),
                NativeMenuTestRow(
                  name: 'Menü testi B',
                  policy: UiKitViewGestureBlockingPolicy.doNotBlockGesture,
                ),
              ],
              if (user != null)
                AppListRow(
                  divided: true,
                  icon: AppIcons.person,
                  title: l.settings,
                  subtitle: l.settingsRowSubtitle,
                  trailing: const RowChevron(),
                  onTap: () => context.push('/profile/settings'),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.cardGapWide),
        StaggerItem(
          index: 4,
          child: GroupedRows(
            rows: [
              AppListRow(
                icon: AppIcons.pin,
                title: l.mosqueAndContact,
                trailing: const RowChevron(),
                onTap: () => context.push('/profile/mosque'),
              ),
              AppListRow(
                divided: true,
                icon: AppIcons.info,
                title: l.aboutThisApp,
                subtitle: version == null ? null : l.versionLabel(version),
                trailing: const RowChevron(),
                onTap: () => showAboutSheet(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        StaggerItem(
          index: 5,
          child: Text(
            l.worksWithoutAccount,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.5).c(context.colors.ink3),
          ),
        ),
      ],
    );
  }

  Widget _serviceRow(
    AppLocalizations l,
    Service service, {
    required bool divided,
    required bool signedIn,
  }) {
    final title = service.title.resolve(l.localeName);
    final summary = service.summary.resolve(l.localeName);
    final icon = AppIcons.forService(service.icon);
    return switch (service.kind) {
      ServiceKind.marriage => _marriageRow(
          l,
          signedIn ? ref.watch(myApplicationProvider).valueOrNull : null,
          title: title,
          summary: summary,
          icon: icon,
          divided: divided,
        ),
      ServiceKind.burial => AppListRow(
          divided: divided,
          icon: icon,
          title: title,
          subtitle: summary.isEmpty ? null : summary,
          trailing: const RowChevron(),
          onTap: () => context.push('/profile/burial'),
        ),
      ServiceKind.info => AppListRow(
          divided: divided,
          icon: icon,
          title: title,
          subtitle: summary.isEmpty ? null : summary,
          trailing: const RowChevron(),
          onTap: () => context.push('/profile/service', extra: service),
        ),
    };
  }

  /// Spec §8a placement table. Signed out or not applied: the plain row.
  /// Applied: "Submitted 12 September" and the "Under review" pill. While
  /// the application loads (or if it can't), the plain row shows — tapping
  /// it still resolves the right screen.
  Widget _marriageRow(
    AppLocalizations l,
    MarriageApplication? application, {
    required String title,
    required String summary,
    required String icon,
    required bool divided,
  }) {
    // The "Under review" state fades in once the application loads.
    return FadeSwitch(
      child: _marriageListRow(
        l,
        application,
        title: title,
        summary: summary,
        icon: icon,
        divided: divided,
        key: ValueKey(application == null),
      ),
    );
  }

  Widget _marriageListRow(
    AppLocalizations l,
    MarriageApplication? application, {
    required String title,
    required String summary,
    required String icon,
    required bool divided,
    Key? key,
  }) {
    return AppListRow(
      key: key,
      divided: divided,
      icon: icon,
      title: title,
      subtitle: application != null
          ? l.submittedOn(dayMonth(l, application.createdAt))
          : (summary.isEmpty ? null : summary),
      trailing: application == null
          ? const RowChevron()
          : const Row(
              mainAxisSize: MainAxisSize.min,
              children: [UnderReviewPill(), SizedBox(width: 8), RowChevron()],
            ),
      onTap: () => MarriageRoutes.open(context, ref),
    );
  }

  Widget _signedOutRow(AppLocalizations l) => HeroRow(
        icon: AppIcons.person,
        title: l.notSignedIn,
        subtitle: l.notSignedInBody,
        circleSize: 46,
      );

  Widget _identityRow(
    AppLocalizations l,
    User user,
    Map<String, dynamic>? profile,
  ) {
    final stored = profile?['full_name'] as String?;
    // '' = an Apple account that shared no name (see "İsim ekle").
    final name = stored == null
        ? user.email?.split('@').first ?? l.member
        : stored.isEmpty
            ? l.member
            : stored;
    final since = _memberSince(l, profile?['created_at'] as String?);
    return Row(
      children: [
        Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.colors.heroCircleBg,
            shape: BoxShape.circle,
          ),
          child: Text(
            _initials(l, name),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ).c(context.colors.onHero),
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ).c(context.colors.onHero),
              ),
              const SizedBox(height: 2),
              Text(
                since,
                style: AppText.countdownSub.c(context.colors.onHeroSecondary),
              ),
            ],
          ),
        ),
        Pressable(
          onTap: () => context.push('/profile/settings'),
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.heroCircleBg,
              shape: BoxShape.circle,
            ),
            child: RowChevron(color: context.colors.onHero, size: 18),
          ),
        ),
      ],
    );
  }

  Widget _detailsCard(
    AppLocalizations l,
    User user,
    Map<String, dynamic>? profile,
  ) {
    final phone = profile?['phone'] as String?;
    final dob = profile?['date_of_birth'] as String?;
    // Placeholder dashes give way to the real details with a cross-fade.
    return FadeSwitch(
      child: _detailRows(l, user, profile, phone, dob),
    );
  }

  Widget _detailRows(
    AppLocalizations l,
    User user,
    Map<String, dynamic>? profile,
    String? phone,
    String? dob,
  ) {
    final fullName = profile?['full_name'] as String?;
    return GroupedRows(
      key: ValueKey(profile == null),
      rows: [
        AppListRow(
          icon: AppIcons.person,
          title: fullName == null || fullName.isEmpty ? '—' : fullName,
          subtitle: l.name,
        ),
        // Only while the name is still the automatic one; set once.
        if (isAutomaticName(fullName, profile?['email'] as String?))
          AppListRow(
            key: const Key('add-name'),
            divided: true,
            icon: AppIcons.person,
            title: l.addName,
            titleStyle: AppText.rowTitle.c(context.colors.green),
            trailing: const RowChevron(),
            onTap: () => showAddNameSheet(context),
          ),
        AppListRow(
          divided: true,
          icon: AppIcons.mail,
          title: user.email ?? '—',
          subtitle: l.email,
        ),
        AppListRow(
          divided: true,
          icon: AppIcons.phone,
          title: phone == null || phone.isEmpty ? l.notAdded : phone,
          subtitle: l.phone,
        ),
        AppListRow(
          divided: true,
          icon: AppIcons.calendar,
          title: _formatDob(l, dob) ?? l.notAdded,
          subtitle: l.dobField,
        ),
      ],
    );
  }

  /// Turkish-aware, so "ismail" gives "İ" in Turkish.
  String _initials(AppLocalizations l, String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return upper('${parts.first[0]}${parts.last[0]}', l.localeName);
    }
    return name.isEmpty ? '?' : upper(name[0], l.localeName);
  }

  String _memberSince(AppLocalizations l, String? createdAt) {
    final date = createdAt == null ? null : DateTime.tryParse(createdAt);
    if (date == null) return l.member;
    return l.memberSince(monthYear(l, date));
  }

  String? _formatDob(AppLocalizations l, String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final date = DateTime.tryParse(raw);
    return date == null ? null : longDate(l, date);
  }
}
