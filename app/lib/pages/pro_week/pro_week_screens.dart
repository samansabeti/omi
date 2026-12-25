// What Home's Pro week line opens once the week has started: the week so far, the last day and,
// after it, what changed. Each one can start Omi's checkout.

import 'package:flutter/material.dart';

import 'package:clock/clock.dart';
import 'package:provider/provider.dart';

import 'package:omi/pages/on_device/free_cap_sheet.dart' show loadFreeCapPrices;
import 'package:omi/pages/paywall/paywall_pacing.dart';
import 'package:omi/pages/pro_week/pro_week_parts.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/experiments/pro_week_experiment.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/registry/events.g.dart';
import 'package:omi/utils/analytics/registry/typed_events.dart';
import 'package:omi/utils/l10n_extensions.dart';
import 'package:omi/utils/other/temp.dart';
import 'package:omi/utils/platform/platform_manager.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

/// Opens the screen for where the week stands. Completes when it is gone.
Future<void> openProWeek(BuildContext context, ProWeek week, {@visibleForTesting ProWeekCheckout? checkout}) {
  final (shown, choice) = switch (week.stage) {
    ProWeekStage.lastDay => (ProWeekShownSurface.lastDay, ProWeekChoiceSurface.lastDay),
    ProWeekStage.ended => (ProWeekShownSurface.backOnFree, ProWeekChoiceSurface.backOnFree),
    _ => (ProWeekShownSurface.week, ProWeekChoiceSurface.week),
  };
  return FreemiumSwitchHandler.runGuardedUpgradeFlow<void>(context, () async {
    final usage = context.read<UsageProvider>();
    PaywallPacing.markShown();
    PlatformManager.instance.analytics
        .paywallOpened(proWeekSource, currentPlan: usage.subscription?.subscription.plan.wireName ?? 'unknown');
    loadFreeCapPrices(usage);
    const TypedEvents().emit(ProWeekShown(surface: shown));
    var bought = false;
    void onStarted() => bought = true;
    switch (week.stage) {
      case ProWeekStage.lastDay:
        await routeToPage(context, ProWeekLastDayPage(week: week, onStarted: onStarted, checkout: checkout));
      case ProWeekStage.ended:
        await showOmiSurfaceSheet<void>(
          context: context,
          showDragHandle: week.used.inMinutes == 0,
          builder: (_) => ProWeekEndedSheet(week: week, onStarted: onStarted, checkout: checkout),
        );
      case ProWeekStage.running || ProWeekStage.available:
        await showOmiSurfaceSheet<void>(
          context: context,
          builder: (_) => ProWeekSheet(week: week, onStarted: onStarted, checkout: checkout),
        );
    }
    const TypedEvents().emit(ProWeekChoice(
      surface: choice,
      choice: bought ? ProWeekChoiceChoice.checkout : ProWeekChoiceChoice.dismissed,
    ));
  });
}

String _date(BuildContext context, ProWeek week) => OmiDateFormat.of(context).monthDay(week.endsAt!.toLocal());

/// The week while it runs: what is on now and what comes after.
class ProWeekSheet extends StatelessWidget {
  const ProWeekSheet({super.key, required this.week, required this.onStarted, this.checkout});

  final ProWeek week;
  final VoidCallback onStarted;
  final ProWeekCheckout? checkout;

  static const _cardRadius = BorderRadius.all(Radius.circular(28));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const dark = OmiPalette.dark;
    return OmiSheetScaffold(
      showCloseButton: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(OmiSpacing.xxs, 0, OmiSpacing.xxs, OmiSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Semantics(header: true, child: Text(l10n.proWeekUnlimitedMinutes, style: OmiType.largeTitle)),
                ),
                OmiCloseButton(color: OmiColors.textSecondary),
              ],
            ),
            Text(
              week.used.inMinutes == 0
                  ? l10n.proWeekDaysLeft(week.daysLeft)
                  : l10n.proWeekDaysUsed(week.daysLeft, proWeekTime(l10n, week.used)),
              style: OmiType.callout.copyWith(color: OmiColors.textTertiary),
            ),
            const SizedBox(height: OmiSpacing.md),
            ProWeekPips(daysLeft: week.daysLeft, height: 8, gap: 5),
            const SizedBox(height: OmiSpacing.lg),
            DecoratedBox(
              decoration: BoxDecoration(color: OmiColors.surface2, borderRadius: _cardRadius),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: _cardRadius,
                      gradient: RadialGradient(
                        center: Alignment.topRight,
                        radius: 1.3,
                        colors: [
                          Color.alphaBlend(OmiColors.categorical[0].withValues(alpha: 0.5), dark.surface0),
                          dark.surface0,
                        ],
                      ),
                    ),
                    child: _CardHalf(
                      title: l10n.omiProPlanName,
                      detail: l10n.proWeekProDetail,
                      pill: l10n.proWeekOnNow,
                      titleColor: dark.textPrimary,
                      detailColor: dark.textSecondary,
                      pillColor: dark.accent,
                      pillTextColor: dark.onAccent,
                      children: [
                        for (final (who, text, color) in [
                          ('maya', l10n.proWeekExampleMaya, OmiColors.categorical[0]),
                          ('leo', l10n.proWeekExampleLeo, OmiColors.categorical[1]),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(top: OmiSpacing.sm),
                            child: ProWeekExampleLine(
                              name: l10n.proWeekExampleNames(who),
                              text: text,
                              avatar: color,
                              onAvatar: dark.textPrimary,
                              nameColor: dark.textSecondary,
                              textColor: dark.textPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _CardHalf(
                    title: l10n.proWeekFrom(_date(context, week)),
                    detail: l10n.proWeekFreeDetail(ProWeekExperiment.freeHours),
                    pill: l10n.free,
                    titleColor: OmiColors.textSecondary,
                    detailColor: OmiColors.textTertiary,
                    pillColor: OmiColors.surface3,
                    pillTextColor: OmiColors.textSecondary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: OmiSpacing.lg),
            ProWeekBuy(label: l10n.proWeekKeep, onStarted: onStarted, checkout: checkout),
          ],
        ),
      ),
    );
  }
}

class _CardHalf extends StatelessWidget {
  const _CardHalf({
    required this.title,
    required this.detail,
    required this.pill,
    required this.titleColor,
    required this.detailColor,
    required this.pillColor,
    required this.pillTextColor,
    this.children = const [],
  });

  final String title;
  final String detail;
  final String pill;
  final Color titleColor;
  final Color detailColor;
  final Color pillColor;
  final Color pillTextColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: OmiType.title3.copyWith(color: titleColor))),
                DecoratedBox(
                  decoration: BoxDecoration(color: pillColor, borderRadius: OmiRadius.pillAll),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.sm, vertical: 5),
                    child:
                        Text(pill, style: OmiType.footnote.copyWith(color: pillTextColor, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OmiSpacing.xxs),
            Text(detail, style: OmiType.subhead.copyWith(color: detailColor)),
            ...children,
          ],
        ),
      );
}

/// The week as seven marks: grey for a day that is gone.
class ProWeekPips extends StatelessWidget {
  const ProWeekPips({super.key, required this.daysLeft, required this.height, required this.gap});

  final int daysLeft;
  final double height;
  final double gap;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(
          children: [
            for (var day = 0; day < ProWeek.totalDays; day++) ...[
              if (day > 0) SizedBox(width: gap),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: day < ProWeek.totalDays - daysLeft ? OmiColors.surface3 : OmiColors.textPrimary,
                    borderRadius: OmiRadius.pillAll,
                  ),
                  child: SizedBox(height: height),
                ),
              ),
            ],
          ],
        ),
      );
}

/// The last day: what the week was used for and what tomorrow brings. Black in both appearances.
class ProWeekLastDayPage extends StatelessWidget {
  const ProWeekLastDayPage({super.key, required this.week, required this.onStarted, this.checkout});

  final ProWeek week;
  final VoidCallback onStarted;
  final ProWeekCheckout? checkout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const dark = OmiPalette.dark;
    final used = week.used.inMinutes > 0;
    final now = clock.now().toLocal();
    final ends = week.endsAt!.toLocal();
    final today = DateUtils.isSameDay(ends, now);
    return Scaffold(
      key: const Key('pro_week_last_day'),
      backgroundColor: dark.surface0,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(OmiSpacing.lg, OmiSpacing.xs, OmiSpacing.lg, OmiSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: OmiCloseButton(color: dark.textPrimary),
                    ),
                    const Spacer(),
                    Semantics(
                      header: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          used ? proWeekTime(l10n, week.used) : l10n.proWeekLastDay,
                          style: OmiType.largeTitle
                              .copyWith(color: dark.textPrimary, fontSize: used ? 72 : 40, letterSpacing: -1.5),
                        ),
                      ),
                    ),
                    if (used) Text(l10n.proWeekInCloud, style: OmiType.title3.copyWith(color: dark.textPrimary)),
                    const SizedBox(height: OmiSpacing.sm),
                    Text(
                      today
                          ? l10n.proWeekToday(ProWeekExperiment.freeHours)
                          : l10n.proWeekTomorrow(ProWeekExperiment.freeHours),
                      style: OmiType.body.copyWith(color: dark.textSecondary),
                    ),
                    const Spacer(flex: 2),
                    const SizedBox(height: OmiSpacing.lg),
                    ProWeekBuy(label: l10n.proWeekKeep, onStarted: onStarted, checkout: checkout, onBlack: true),
                    TextButton(
                      key: const Key('pro_week_go_back'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(kOmiMinTapTarget)),
                      child: Text(l10n.proWeekGoBack, style: OmiType.headline.copyWith(color: dark.textPrimary)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// After the week: what it was used for, over what the account has now.
class ProWeekEndedSheet extends StatelessWidget {
  const ProWeekEndedSheet({super.key, required this.week, required this.onStarted, this.checkout});

  final ProWeek week;
  final VoidCallback onStarted;
  final ProWeekCheckout? checkout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const dark = OmiPalette.dark;
    return OmiSheetScaffold(
      showCloseButton: false,
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (week.used.inMinutes > 0)
              DecoratedBox(
                decoration: BoxDecoration(color: dark.surface0, borderRadius: OmiRadius.sheetTop),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, OmiSpacing.lg, 20, OmiSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.proWeekYours, style: OmiType.subhead.copyWith(color: dark.textSecondary)),
                      Text(
                        proWeekTime(l10n, week.used),
                        style: OmiType.largeTitle.copyWith(color: dark.textPrimary, fontSize: 56, letterSpacing: -1),
                      ),
                      Text(l10n.proWeekInCloudSevenDays, style: OmiType.subhead.copyWith(color: dark.textSecondary)),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, OmiSpacing.md, 20, OmiSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProWeekTable(
                    heading: (l10n.proWeekBackOnFree, l10n.proWeekName, l10n.episodeNow),
                    rows: [
                      (
                        l10n.proWeekOmiCloud,
                        l10n.proWeekUnlimited,
                        l10n.proWeekHoursAMonth(ProWeekExperiment.freeHours)
                      ),
                      (l10n.proWeekSpeakerNames, l10n.proWeekAutomatic, l10n.proWeekByHand),
                    ],
                  ),
                  const SizedBox(height: OmiSpacing.md),
                  ProWeekBuy(label: l10n.proWeekGetOmiPro, onStarted: onStarted, checkout: checkout),
                  OmiButton.tertiary(
                    key: const Key('pro_week_not_now'),
                    label: l10n.notNow,
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
