// The parts every screen of the free Pro week shares: how a length of time reads, the comparison
// table, the example lines and the button that buys Omi Pro.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import 'package:omi/l10n/app_localizations.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart' show freeCapPricesLoading;
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/pages/paywall/paywall_router.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/l10n_extensions.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

/// The paywall `source` analytics see.
const proWeekSource = 'pro_week';

/// "6h 40m", "40m", "2h".
String proWeekTime(AppLocalizations l10n, Duration time) {
  final hours = time.inHours;
  final minutes = time.inMinutes % 60;
  if (hours == 0) return l10n.timeCompactMins(minutes);
  return minutes == 0 ? l10n.timeCompactHours(hours) : l10n.timeCompactHoursAndMins(hours, minutes);
}

/// The price after the week: the yearly one, else the monthly one. The week was the trial, so no
/// free days are offered on top.
PaywallPrice? proWeekPrice(UsageProvider usage) {
  final offer = PaywallOffer.forUsage(usage);
  return offer?.yearly ?? offer?.monthly;
}

/// Starts Omi's checkout; tests swap in a fake.
typedef ProWeekCheckout = Future<PaywallCheckoutOutcome> Function(BuildContext context, PaywallPrice price);

Future<PaywallCheckoutOutcome> _startCheckout(BuildContext context, PaywallPrice price) => PaywallCheckout.start(
      context,
      priceId: price.priceId,
      plan: PaywallOffer.forUsage(context.read<UsageProvider>())?.tierId ?? 'unlimited_v2',
      interval: price.interval,
      source: proWeekSource,
      currency: price.currency,
    );

/// The primary button that buys Omi Pro, and its price. It closes the screen it is on once the
/// reader has bought; a checkout they left returns to it.
class ProWeekBuy extends StatelessWidget {
  const ProWeekBuy({super.key, required this.label, required this.onStarted, this.checkout, this.onBlack = false});

  final String label;

  /// The reader tapped the button, whatever the checkout ends in.
  final VoidCallback onStarted;
  final ProWeekCheckout? checkout;

  /// On the black last-day page.
  final bool onBlack;

  Future<void> _buy(BuildContext context, PaywallPrice? price) async {
    onStarted();
    final navigator = Navigator.of(context);
    if (price == null) {
      // No price to charge here: the plans every other reader gets, already counted as opened.
      final below = navigator.context;
      navigator.pop();
      if (await PaywallRouter.openVariant(below, source: proWeekSource, trackOpen: false)) return;
      if (below.mounted) await showPlansSheetPrompt(below, source: proWeekSource, trackOpen: false);
      return;
    }
    final outcome = await (checkout ?? _startCheckout)(context, price);
    if (outcome != PaywallCheckoutOutcome.purchased && outcome != PaywallCheckoutOutcome.alreadyPaid) return;
    unawaited(ProWeekController.instance.refreshIfDue(force: true));
    if (context.mounted && ModalRoute.of(context)?.isCurrent == true) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final usage = context.watch<UsageProvider>();
    final price = proWeekPrice(usage);
    final loading = price == null && freeCapPricesLoading(usage);
    const dark = OmiPalette.dark;
    final strong = onBlack ? dark.textPrimary : OmiColors.textPrimary;
    final quiet = onBlack ? dark.textSecondary : OmiColors.textTertiary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OmiButton(
          key: const Key('pro_week_buy'),
          label: label,
          pill: true,
          expand: true,
          maxLines: null,
          colors: onBlack ? OmiButtonColors(background: dark.accent, foreground: dark.onAccent) : null,
          isLoading: loading,
          onPressed: () => _buy(context, price),
        ),
        const SizedBox(height: OmiSpacing.sm),
        Text.rich(
          key: const Key('pro_week_price'),
          TextSpan(children: [
            if (price != null)
              TextSpan(
                text: '${price.recurringLabel(context)}. ',
                style: TextStyle(color: strong, fontWeight: FontWeight.w600),
              ),
            TextSpan(text: context.l10n.paywallCancelAnytime),
          ]),
          textAlign: TextAlign.center,
          style: OmiType.footnote.copyWith(color: quiet),
        ),
      ],
    );
  }
}

/// Two plans side by side, the second one in bold.
class ProWeekTable extends StatelessWidget {
  const ProWeekTable({super.key, required this.heading, required this.rows});

  final (String, String, String) heading;
  final List<(String, String, String)> rows;

  @override
  Widget build(BuildContext context) {
    TableRow row((String, String, String) cells, {bool first = false}) => TableRow(
          decoration: first ? null : BoxDecoration(border: Border(top: BorderSide(color: OmiColors.surface2))),
          children: [
            _cell(Text(cells.$1, style: first ? OmiType.headline : OmiType.subhead)),
            _cell(Text(cells.$2,
                textAlign: TextAlign.end, style: OmiType.subhead.copyWith(color: OmiColors.textTertiary))),
            _cell(
                Text(cells.$3, textAlign: TextAlign.end, style: OmiType.subhead.copyWith(fontWeight: FontWeight.w600))),
          ],
        );
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.35), 1: FlexColumnWidth(), 2: FlexColumnWidth(1.15)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [row(heading, first: true), for (final cells in rows) row(cells)],
    );
  }

  static Widget _cell(Text text) => Padding(
        padding: EdgeInsetsDirectional.only(start: text.textAlign == null ? 0 : OmiSpacing.xs, top: 12, bottom: 12),
        child: text,
      );
}

/// One made-up line with the name of who said it.
class ProWeekExampleLine extends StatelessWidget {
  const ProWeekExampleLine({
    super.key,
    required this.name,
    required this.text,
    required this.avatar,
    required this.onAvatar,
    required this.nameColor,
    required this.textColor,
  });

  final String name;
  final String text;
  final Color avatar;
  final Color onAvatar;
  final Color nameColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 16,
              backgroundColor: avatar,
              child: Text(
                name.characters.first,
                textScaler: TextScaler.noScaling,
                style: OmiType.footnote.copyWith(color: onAvatar, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: OmiSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: OmiType.footnote.copyWith(color: nameColor, fontWeight: FontWeight.w600)),
                Text(text, style: OmiType.callout.copyWith(color: textColor)),
              ],
            ),
          ),
        ],
      );
}
