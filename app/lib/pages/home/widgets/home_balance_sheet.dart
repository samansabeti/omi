// What Upgrade on Home's balance card and the free limit open: the balance, what Omi Pro adds, and the primary button
// that starts Omi's own checkout.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import 'package:omi/models/home_balance.dart';
import 'package:omi/pages/home/widgets/home_balance_card.dart';
import 'package:omi/pages/home/widgets/home_balance_visual.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart';
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/pages/paywall/paywall_pacing.dart';
import 'package:omi/pages/paywall/paywall_router.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/experiments/home_balance_experiment.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/registry/events.g.dart';
import 'package:omi/utils/analytics/registry/typed_events.dart';
import 'package:omi/utils/l10n_extensions.dart';
import 'package:omi/utils/platform/platform_manager.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

/// The paywall `source` analytics see.
const homeBalanceSource = 'home_balance';

/// Starts Omi's checkout for [offer]; tests swap in a fake.
typedef HomeBalanceCheckout = Future<PaywallCheckoutOutcome> Function(BuildContext context, FreeCapOffer offer);

/// What the reader did in the sheet; null is closing it.
enum HomeBalanceChoice { startTrial, upgrade, transcribeOnPhone }

/// Home's card opens the sheet for the balance on hand, or nothing when there is none any more.
Future<void> showHomeBalanceSheet(BuildContext context, {@visibleForTesting HomeBalanceCheckout? checkout}) =>
    FreemiumSwitchHandler.runGuardedUpgradeFlow(context, () async {
      final balance = HomeBalance.of(context.read<UsageProvider>());
      if (balance == null) return;
      final choice = await openHomeBalanceSheet(context, source: homeBalanceSource, checkout: checkout);
      const TypedEvents().emit(PlanBalanceSheetChoice(
        choice: switch (choice) {
          HomeBalanceChoice.startTrial => PlanBalanceSheetChoiceChoice.startTrial,
          HomeBalanceChoice.upgrade => PlanBalanceSheetChoiceChoice.upgrade,
          HomeBalanceChoice.transcribeOnPhone => PlanBalanceSheetChoiceChoice.transcribeOnPhone,
          null => PlanBalanceSheetChoiceChoice.dismissed,
        },
        state: PlanBalanceSheetChoiceState.values.byName(balance.state(HomeBalanceExperiment.lowMinutes).name),
      ));
      if (choice == HomeBalanceChoice.transcribeOnPhone && context.mounted) {
        await FreemiumSwitchHandler.choosePhone(context);
      }
    });

/// The sheet itself, for the card and for the free limit ([FreemiumSwitchHandler]). [source] is the
/// opener in analytics, through to checkout. Callers hold [FreemiumSwitchHandler.runGuardedUpgradeFlow].
Future<HomeBalanceChoice?> openHomeBalanceSheet(
  BuildContext context, {
  required String source,
  @visibleForTesting HomeBalanceCheckout? checkout,
}) async {
  final usage = context.read<UsageProvider>();
  final balance = HomeBalance.of(usage);
  if (balance == null) return null;
  PaywallPacing.markShown();
  // Seen at 0, from the card or by itself: it does not open by itself again this month.
  if (balance.minutesLeft == 0) FreemiumSwitchHandler.markLimitSheetShown();
  PlatformManager.instance.analytics
      .paywallOpened(source, currentPlan: usage.subscription?.subscription.plan.wireName ?? 'unknown');
  loadFreeCapPrices(usage);
  // A checkout the reader left, then the sheet closed: still a started checkout, not "dismissed".
  HomeBalanceChoice? started;
  final closed = await showOmiSurfaceSheet<HomeBalanceChoice>(
    context: context,
    builder: (_) => HomeBalanceSheet(
      usage: usage,
      initial: balance,
      source: source,
      checkout: checkout,
      onStarted: (choice) => started = choice,
    ),
  );
  return closed ?? started;
}

class HomeBalanceSheet extends StatefulWidget {
  const HomeBalanceSheet({
    super.key,
    required this.usage,
    required this.initial,
    required this.onStarted,
    this.source = homeBalanceSource,
    this.checkout,
  });

  final UsageProvider usage;

  /// The balance the sheet opened with. It stays on screen if the plan stops having one.
  final HomeBalance initial;
  final String source;
  final HomeBalanceCheckout? checkout;

  /// The reader tapped the primary button, whatever the checkout ends in.
  final ValueChanged<HomeBalanceChoice> onStarted;

  @override
  State<HomeBalanceSheet> createState() => _HomeBalanceSheetState();
}

class _HomeBalanceSheetState extends State<HomeBalanceSheet> {
  late HomeBalance _balance = widget.initial;

  void _close([HomeBalanceChoice? choice]) {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(choice);
  }

  Future<void> _upgrade(FreeCapOffer? offer) async {
    widget.onStarted(offer?.trialDays != null ? HomeBalanceChoice.startTrial : HomeBalanceChoice.upgrade);
    if (offer == null) {
      // No price to charge here: the paywall this reader gets everywhere else, already counted as opened.
      final navigator = Navigator.of(context);
      final below = navigator.context;
      navigator.pop();
      if (await PaywallRouter.openVariant(below, source: widget.source, trackOpen: false)) return;
      if (below.mounted) await showPlansSheetPrompt(below, source: widget.source, trackOpen: false);
      return;
    }
    final outcome = await (widget.checkout ?? _startCheckout)(context, offer);
    if (outcome == PaywallCheckoutOutcome.cancelled || outcome == PaywallCheckoutOutcome.failed) return;
    _close();
  }

  Future<PaywallCheckoutOutcome> _startCheckout(BuildContext context, FreeCapOffer offer) => PaywallCheckout.start(
        context,
        priceId: offer.price.priceId,
        plan: PaywallOffer.forUsage(context.read<UsageProvider>())?.tierId ?? 'unlimited_v2',
        interval: offer.price.interval,
        source: widget.source,
        trialDays: offer.trialDays,
        currency: offer.price.currency,
      );

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.usage, builder: (context, _) => _buildSheet(context));

  Widget _buildSheet(BuildContext context) {
    _balance = HomeBalance.of(widget.usage) ?? _balance;
    final l10n = context.l10n;
    final balance = _balance;
    final state = balance.state(HomeBalanceExperiment.lowMinutes);
    final usedUp = state == HomeBalanceState.usedUp;
    // At 0 the sheet asks what today's limit sheet asks: Omi Pro, or this phone.
    final offersPhone = usedUp && (balance.onBasic || HomeBalance.phoneTakesOver);
    final resets = OmiDateFormat.of(context).monthDay(balance.resetsAt);
    final offer = freeCapUpgradeOffer(widget.usage, ownCheckout: true);
    final loading = offer == null && freeCapPricesLoading(widget.usage);
    final trialDays = offer?.trialDays;
    // A yearly plan leads with its monthly figure, with the billed amount on the same line.
    final plan = offer?.price;
    final price = plan?.interval == 'year'
        ? l10n.yearlySwitchFirstYearValue(plan!.formattedPerMonth, plan.formatted)
        : plan?.recurringLabel(context);
    return OmiSheetScaffold(
      title: l10n.homeBalanceMinutesLeft(balance.minutesLeft),
      titleStyle: usedUp ? OmiType.title1.copyWith(color: homeBalanceColor(state)) : OmiType.title1,
      onClose: _close,
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: OmiSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    offersPhone
                        ? l10n.homeBalanceKeepGoing(resets)
                        : l10n.homeBalanceOfFreeMinutes(balance.limitMinutes, resets),
                    style: OmiType.subhead.copyWith(color: OmiColors.textTertiary),
                  ),
                  const SizedBox(height: OmiSpacing.md),
                  HomeBalanceBar(balance: balance, state: state),
                  const SizedBox(height: OmiSpacing.lg),
                  if (_showsExample(context, balance))
                    HomeBalanceVisual(
                      phoneTitle: balance.onBasic
                          ? l10n.deviceRightNow
                          : usedUp
                              ? l10n.thisPhone
                              : l10n.homeBalanceAtZero,
                    )
                  else
                    ..._benefits(context),
                  const SizedBox(height: OmiSpacing.lg),
                  OmiButton(
                    key: const Key('home_balance_upgrade'),
                    label: trialDays != null ? l10n.homeBalanceTryUnlimited : l10n.upgradeToPro,
                    pill: true,
                    expand: true,
                    maxLines: null,
                    isLoading: loading,
                    onPressed: () => _upgrade(offer),
                  ),
                  if (price != null || loading) ...[
                    const SizedBox(height: OmiSpacing.xs),
                    Text(
                      price == null ? '' : (trialDays != null ? l10n.homeBalanceTrialPrice(trialDays, price) : price),
                      key: const Key('home_balance_price'),
                      textAlign: TextAlign.center,
                      style: OmiType.footnote,
                    ),
                  ],
                ],
              ),
            ),
            if (offersPhone)
              Padding(
                padding: const EdgeInsets.fromLTRB(OmiSpacing.md, OmiSpacing.xs, OmiSpacing.md, 0),
                child: OmiButton.tertiary(
                  key: const Key('home_balance_phone'),
                  label: l10n.onDeviceTranscribeOnPhone,
                  onPressed: () => _close(HomeBalanceChoice.transcribeOnPhone),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The example claims what this phone writes, so it needs a phone that transcribes, or will at 0.
  static bool _showsExample(BuildContext context, HomeBalance balance) =>
      HomeBalanceExperiment.sheetVisual &&
      HomeBalanceVisual.supports(context) &&
      (balance.onBasic || HomeBalance.phoneTakesOver);

  static List<Widget> _benefits(BuildContext context) {
    final l10n = context.l10n;
    return [
      Text(l10n.omiProPlanName, style: OmiType.headline),
      const SizedBox(height: OmiSpacing.sm),
      for (final line in [l10n.freeCapProUnlimited, l10n.freeCapProAccuracy, l10n.homeBalanceSpeakerNames])
        Padding(
          padding: const EdgeInsets.only(bottom: OmiSpacing.sm),
          child: Row(
            children: [
              Icon(Icons.check, size: 20, color: OmiColors.textPrimary),
              const SizedBox(width: OmiSpacing.sm),
              Expanded(child: Text(line, style: OmiType.callout)),
            ],
          ),
        ),
    ];
  }
}
