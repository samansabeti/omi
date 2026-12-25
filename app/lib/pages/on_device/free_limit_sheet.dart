// The free plan's limit sheet in the two test arms of `free-limit-sheet`: what Omi Pro writes, over
// what this phone writes (or over what happens without either), and a primary button that starts
// Omi's own checkout. Today's sheet, the control, is free_cap_sheet.dart.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:omi/models/subscription.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart';
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/capture/stt_mode_resolver.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/l10n_extensions.dart';

/// Starts Omi's checkout for [offer]; tests swap in a fake.
typedef FreeLimitCheckout = Future<PaywallCheckoutOutcome> Function(BuildContext context, FreeCapOffer offer);

/// How the sheet ended.
enum FreeLimitResult {
  /// Paid, or the purchase is being confirmed.
  checkedOut,

  /// Omi Pro was tapped with no price to charge here: the opener shows its usual paywall.
  upgradeElsewhere,

  transcribeOnPhone,
}

/// Whether the sheet's words are true for this account: the month's free minutes are spent. A trial
/// whose first charge was declined needs its card, and a credit still pays for the cloud, so both
/// keep today's sheet.
bool freeLimitSheetFits(UsageProvider usage) {
  final subscription = usage.subscription;
  return subscription != null &&
      SttModeResolver.wantsOnDevice(subscription.transcriptionAllowance) &&
      subscription.paymentIssue == null &&
      !subscription.subscription.cancelAtPeriodEnd;
}

/// Shows the sheet until the reader pays, picks the phone or closes it. A checkout they left keeps
/// it open. [onUpgrade] runs on each tap of the primary button.
Future<FreeLimitResult?> showFreeLimitSheet(
  BuildContext context, {
  required UsageProvider usage,
  required bool offersPhone,
  required String source,
  VoidCallback? onUpgrade,
  @visibleForTesting FreeLimitCheckout? checkout,
}) =>
    showOmiSurfaceSheet<FreeLimitResult>(
      context: context,
      builder: (_) => FreeLimitSheet(
        usage: usage,
        offersPhone: offersPhone,
        onUpgrade: onUpgrade,
        checkout: checkout ??
            (context, offer) => PaywallCheckout.start(
                  context,
                  priceId: offer.price.priceId,
                  plan: PaywallOffer.forUsage(usage)?.tierId ?? 'unlimited_v2',
                  interval: offer.price.interval,
                  source: source,
                  trialDays: offer.trialDays,
                  currency: offer.price.currency,
                ),
      ),
    );

class FreeLimitSheet extends StatefulWidget {
  const FreeLimitSheet({
    super.key,
    required this.usage,
    required this.offersPhone,
    required this.checkout,
    this.onUpgrade,
  });

  final UsageProvider usage;
  final bool offersPhone;
  final FreeLimitCheckout checkout;
  final VoidCallback? onUpgrade;

  @override
  State<FreeLimitSheet> createState() => _FreeLimitSheetState();
}

class _FreeLimitSheetState extends State<FreeLimitSheet> {
  bool _checkingOut = false;

  void _close([FreeLimitResult? result]) {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(result);
  }

  Future<void> _upgrade(FreeCapOffer? offer) async {
    if (_checkingOut) return;
    widget.onUpgrade?.call();
    if (offer == null) return _close(FreeLimitResult.upgradeElsewhere);
    _checkingOut = true;
    try {
      final outcome = await widget.checkout(context, offer);
      if (outcome == PaywallCheckoutOutcome.cancelled || outcome == PaywallCheckoutOutcome.failed) return;
      _close(FreeLimitResult.checkedOut);
    } finally {
      _checkingOut = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.usage, builder: (context, _) => _sheet(context));

  Widget _sheet(BuildContext context) {
    final l10n = context.l10n;
    final offer = freeCapUpgradeOffer(widget.usage, ownCheckout: true);
    final loading = offer == null && freeCapPricesLoading(widget.usage);
    final trialDays = offer?.trialDays;
    final price = offer?.price.recurringLabel(context);
    return OmiSheetScaffold(
      showCloseButton: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: OmiSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _Used(subscription: widget.usage.subscription)),
                OmiCloseButton(onPressed: _close, color: OmiColors.textSecondary),
              ],
            ),
            DecoratedBox(
              decoration: BoxDecoration(color: OmiColors.accent, borderRadius: OmiRadius.pillAll),
              child: const SizedBox(height: 8),
            ),
            const SizedBox(height: OmiSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                widget.offersPhone ? l10n.planChoiceRowTitle : l10n.freeLimitKeepGoing,
                style: OmiType.title2.copyWith(fontSize: 23, letterSpacing: -0.45),
              ),
            ),
            const SizedBox(height: OmiSpacing.md),
            _Comparison(trialDays: trialDays, offersPhone: widget.offersPhone),
            const SizedBox(height: OmiSpacing.md),
            // Held empty while the price loads, so nothing moves when it arrives.
            if (price != null || loading) ...[
              Text.rich(
                TextSpan(children: [
                  if (price != null) ...[
                    TextSpan(
                      text: trialDays == null ? price : l10n.freeLimitThenPrice(price),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextSpan(
                      text: trialDays == null ? ' · ${l10n.paywallCancelAnytime}' : ' ${l10n.paywallCancelAnytime}',
                      style: TextStyle(color: OmiColors.textTertiary),
                    ),
                  ],
                ]),
                key: const Key('free_limit_price'),
                textAlign: TextAlign.center,
                style: OmiType.subhead,
              ),
              const SizedBox(height: OmiSpacing.sm),
            ],
            OmiButton(
              key: const Key('free_limit_upgrade'),
              label: trialDays == null ? l10n.upgradeToPro : l10n.freeLimitStartTrial(trialDays),
              pill: true,
              expand: true,
              maxLines: null,
              isLoading: loading,
              onPressed: () => _upgrade(offer),
            ),
            if (widget.offersPhone)
              Padding(
                padding: const EdgeInsets.only(top: OmiSpacing.xs),
                child: OmiButton.tertiary(
                  key: const Key('free_limit_phone'),
                  label: l10n.onDeviceTranscribeOnPhone,
                  onPressed: () => _close(FreeLimitResult.transcribeOnPhone),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "5h of 5h used this month". The minutes are spent, so used is the plan's whole allowance.
class _Used extends StatelessWidget {
  const _Used({required this.subscription});

  final UserSubscriptionResponse? subscription;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hours = (subscription?.transcriptionSecondsLimit ?? 0) ~/ 3600;
    if (hours == 0) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: l10n.freeLimitUsed(hours, hours), style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: ' ${l10n.freeLimitThisMonth}', style: TextStyle(color: OmiColors.textTertiary)),
      ]),
      style: OmiType.body,
    );
  }
}

/// Omi Pro's card over the other way: one short conversation written both ways. The misheard line
/// only works in the language it was written in, so other languages see the words without it.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.trialDays, required this.offersPhone});

  final int? trialDays;
  final bool offersPhone;

  static const _radius = BorderRadius.all(Radius.circular(28));

  /// Omi Pro's half is dark in both appearances.
  static const _dark = OmiPalette.dark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final example = Localizations.localeOf(context).languageCode == 'en';
    final blue = OmiColors.categorical[0];
    final teal = OmiColors.categorical[1];
    final days = trialDays;
    return DecoratedBox(
      decoration: BoxDecoration(color: OmiColors.surface2, borderRadius: _radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: _dark.surface0,
              borderRadius: _radius,
              gradient: RadialGradient(
                center: const Alignment(0.76, -1),
                radius: 1.9,
                colors: [
                  for (final alpha in const [0.5, 0.2, 0.0])
                    Color.alphaBlend(blue.withValues(alpha: alpha), _dark.surface0),
                ],
                stops: const [0, 0.44, 0.84],
              ),
            ),
            child: _Half(
              title: l10n.omiProPlanName,
              detail: l10n.freeLimitProDetail,
              titleColor: _dark.textPrimary,
              detailColor: _dark.textSecondary,
              pill: days == null ? null : l10n.freeLimitDaysFree(days),
              pillColor: _dark.accent,
              pillTextColor: _dark.onAccent,
              lines: [
                if (example) ...[
                  _Line(
                    avatar: _Initial(name: l10n.freeLimitExampleFirstName, color: blue),
                    name: l10n.freeLimitExampleFirstName,
                    text: l10n.freeLimitExampleFirstLine,
                    color: _dark.textPrimary,
                    nameColor: Color.alphaBlend(blue.withValues(alpha: 0.55), _dark.textPrimary),
                  ),
                  _Line(
                    avatar: _Initial(name: l10n.freeLimitExampleSecondName, color: teal),
                    name: l10n.freeLimitExampleSecondName,
                    text: l10n.freeLimitExampleSecondLine,
                    color: _dark.textPrimary,
                    nameColor: Color.alphaBlend(teal.withValues(alpha: 0.55), _dark.textPrimary),
                  ),
                ],
              ],
            ),
          ),
          _Half(
            title: offersPhone ? l10n.thisPhone : l10n.freeLimitWithoutIt,
            detail: offersPhone ? l10n.freeLimitPhoneDetail : l10n.freeLimitWaitDetail,
            titleColor: OmiColors.textSecondary,
            detailColor: OmiColors.textTertiary,
            pill: l10n.free,
            pillColor: OmiColors.surface3,
            pillTextColor: OmiColors.textSecondary,
            lines: [
              if (offersPhone && example)
                _Line(
                  avatar: CircleAvatar(radius: 16, backgroundColor: OmiColors.surface3),
                  text: l10n.freeLimitExamplePhoneLine,
                  color: OmiColors.textTertiary,
                )
              else if (!offersPhone)
                const ExcludeSemantics(child: _Waiting()),
            ],
          ),
        ],
      ),
    );
  }
}

class _Half extends StatelessWidget {
  const _Half({
    required this.title,
    required this.detail,
    required this.titleColor,
    required this.detailColor,
    required this.pill,
    required this.pillColor,
    required this.pillTextColor,
    required this.lines,
  });

  final String title;
  final String detail;
  final Color titleColor;
  final Color detailColor;
  final String? pill;
  final Color pillColor;
  final Color pillTextColor;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) {
    final pill = this.pill;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: OmiSpacing.sm,
            runSpacing: OmiSpacing.xxs,
            children: [
              Text(title, style: OmiType.title3.copyWith(color: titleColor)),
              if (pill != null)
                DecoratedBox(
                  decoration: BoxDecoration(color: pillColor, borderRadius: OmiRadius.pillAll),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.sm, vertical: 5),
                    child: Text(
                      pill,
                      style: OmiType.footnote.copyWith(color: pillTextColor, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: OmiSpacing.xxs),
          Text(detail, style: OmiType.subhead.copyWith(color: detailColor)),
          for (final line in lines) Padding(padding: const EdgeInsets.only(top: OmiSpacing.sm), child: line),
        ],
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CircleAvatar(
          radius: 16,
          backgroundColor: color,
          child: Text(
            name.characters.first,
            textScaler: TextScaler.noScaling,
            style: OmiType.footnote.copyWith(color: OmiPalette.dark.textPrimary, fontWeight: FontWeight.w600),
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.avatar, required this.text, required this.color, this.name, this.nameColor});

  final Widget avatar;
  final String text;
  final Color color;
  final String? name;
  final Color? nameColor;

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        avatar,
        const SizedBox(width: OmiSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name != null)
                Text(name, style: OmiType.footnote.copyWith(color: nameColor, fontWeight: FontWeight.w600)),
              Text(text, style: OmiType.callout.copyWith(color: color)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A recording that waits: a lock and two blank lines.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width) => FractionallySizedBox(
          widthFactor: width,
          child: DecoratedBox(
            decoration: BoxDecoration(color: OmiColors.surface3, borderRadius: OmiRadius.pillAll),
            child: const SizedBox(height: 10),
          ),
        );
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: OmiColors.surface3,
          child: Icon(Icons.lock_outline_rounded, size: 17, color: OmiColors.textSecondary),
        ),
        const SizedBox(width: OmiSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [bar(0.88), const SizedBox(height: 9), bar(0.56)],
          ),
        ),
      ],
    );
  }
}
