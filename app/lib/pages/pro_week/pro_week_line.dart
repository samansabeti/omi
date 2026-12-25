// Home's one line about the free Pro week, between the Home/Tasks tabs and Today, and the two
// screens that open by themselves once: the offer and the last day.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:clock/clock.dart';
import 'package:provider/provider.dart';

import 'package:omi/backend/preferences.dart';
import 'package:omi/pages/pro_week/pro_week_gift_sheet.dart';
import 'package:omi/pages/pro_week/pro_week_screens.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/experiments/pro_week_experiment.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/l10n_extensions.dart';

/// The offer and the last day, each opened by the app once per account.
abstract final class ProWeekPrompt {
  static const promptId = 'pro-week';

  static String _key(ProWeekStage stage) => 'proWeekOpened:${stage.name}:${SharedPreferencesUtil().uid}';

  /// The app already opened [stage] by itself.
  static bool opened(ProWeekStage stage) => SharedPreferencesUtil().getBool(_key(stage));

  static ProWeek? _due(BuildContext context) {
    if (!context.mounted || !sells(context.read<UsageProvider?>())) return null;
    final week = ProWeekController.instance.week;
    final stage = week?.stage;
    return (stage == ProWeekStage.available || stage == ProWeekStage.lastDay) && !opened(stage!) ? week : null;
  }

  /// No offer in a build or a region that sells no plan.
  static bool sells(UsageProvider? usage) => usage != null && usage.showSubscriptionUI;

  /// Queues the screen that is due. [context] is Home's.
  static void openOnce(
    BuildContext context, {
    required bool Function() canShowNow,
    VoidCallback? onShown,
    PromptQueue? queue,
  }) {
    if (_due(context) == null) return;
    (queue ?? PromptQueue.instance).enqueue(
      promptId,
      PromptPriority.normal,
      canShowNow: canShowNow,
      show: (_) async {
        // It may have waited behind a recording or another prompt.
        final week = _due(context);
        if (week == null || !context.mounted) return;
        onShown?.call();
        unawaited(SharedPreferencesUtil().saveBool(_key(week.stage), true));
        if (week.stage == ProWeekStage.available) {
          await showProWeekGift(context, ProWeekGiftSource.appOpen);
        } else {
          await openProWeek(context, week);
        }
      },
    );
  }
}

/// Decides whether Home shows the line. Draws nothing for `control`, outside the test, before the
/// offer opened once, and once "Back on Free" has been up for [ProWeekExperiment.afterDays].
class ProWeekSlot extends StatefulWidget {
  const ProWeekSlot({super.key});

  @override
  State<ProWeekSlot> createState() => _ProWeekSlotState();
}

class _ProWeekSlotState extends State<ProWeekSlot> with WidgetsBindingObserver {
  Timer? _turn;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ServerExperiments.instance.listenable.addListener(_refresh);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => unawaited(ProWeekController.instance.refreshIfDue());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ServerExperiments.instance.listenable.removeListener(_refresh);
    _turn?.cancel();
    super.dispose();
  }

  Future<void> _open(ProWeek week) async {
    if (_opening) return;
    _opening = true;
    try {
      if (week.stage == ProWeekStage.available) {
        await showProWeekGift(context, ProWeekGiftSource.homeRow);
      } else {
        await openProWeek(context, week);
      }
    } finally {
      _opening = false;
    }
  }

  /// Rebuilds when the day count, the last day or the end is due, and reads the plan again at the end.
  void _watch(ProWeek week) {
    _turn?.cancel();
    _turn = null;
    final endsAt = week.endsAt;
    if (endsAt == null || week.stage == ProWeekStage.ended) return;
    final left = endsAt.difference(clock.now());
    final untilTurn = Duration(seconds: left.inSeconds % Duration.secondsPerDay + 1);
    final usage = context.read<UsageProvider?>();
    _turn = Timer(untilTurn, () {
      if (!mounted) return;
      if (week.stage == ProWeekStage.lastDay) unawaited(usage?.fetchSubscription(fresh: true));
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ProWeekController.instance,
        builder: (context, _) {
          final week = ProWeekController.instance.week;
          final sells = context.select<UsageProvider?, bool>(ProWeekPrompt.sells);
          if (week == null || !sells) return const SizedBox.shrink();
          _watch(week);
          final hidden = switch (week.stage) {
            ProWeekStage.available => !ProWeekPrompt.opened(ProWeekStage.available),
            ProWeekStage.ended => clock.now().difference(week.endsAt!) >= Duration(days: ProWeekExperiment.afterDays),
            _ => false,
          };
          return hidden ? const SizedBox.shrink() : ProWeekLine(week: week, onTap: () => _open(week));
        },
      );
}

/// The line itself: 48pt, one button.
class ProWeekLine extends StatelessWidget {
  const ProWeekLine({super.key, required this.week, required this.onTap});

  final ProWeek week;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final over = week.stage == ProWeekStage.ended;
    final quiet = OmiType.subhead.copyWith(color: OmiColors.textTertiary);
    final strong = OmiType.subhead.copyWith(fontWeight: FontWeight.w600);
    final (title, action) = switch (week.stage) {
      ProWeekStage.available => (l10n.proWeekYourFree, '${l10n.proWeekNoCard}, ${l10n.start}'),
      ProWeekStage.running => (l10n.proWeekDaysLeft(week.daysLeft), null),
      ProWeekStage.lastDay => (l10n.proWeekLastDay, l10n.proWeekSeeWeek),
      ProWeekStage.ended => (l10n.proWeekBackOnFree, l10n.proWeekGetPro),
    };
    final trailing = switch (week.stage) {
      ProWeekStage.available => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.proWeekNoCard, style: OmiType.footnote.copyWith(color: OmiColors.textTertiary)),
            const SizedBox(width: OmiSpacing.xs),
            DecoratedBox(
              decoration: BoxDecoration(color: OmiColors.surface3, borderRadius: OmiRadius.pillAll),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.sm, vertical: 6),
                child: Text(l10n.start, style: strong),
              ),
            ),
          ],
        ),
      ProWeekStage.running => SizedBox(
          width: 110,
          child: ProWeekPips(daysLeft: week.daysLeft, height: 5, gap: 4),
        ),
      ProWeekStage.lastDay => Text(l10n.proWeekSeeWeek, style: quiet),
      ProWeekStage.ended => Text(l10n.proWeekGetPro, style: strong),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.md),
      child: Semantics(
        button: true,
        label: action == null ? title : '$title, $action',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          key: const Key('pro_week_line'),
          color: OmiColors.surface1,
          borderRadius: OmiRadius.xlAll,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.fromLTRB(10, 6, week.stage == ProWeekStage.available ? 8 : 6, 6),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: over ? OmiColors.surface3 : OmiColors.accent,
                      child: Image.asset(
                        'assets/images/herologo.png',
                        width: 14,
                        color: over ? OmiColors.textTertiary : OmiColors.onAccent,
                      ),
                    ),
                    const SizedBox(width: OmiSpacing.xs),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: OmiSpacing.xs,
                        children: [Text(title, style: strong), trailing],
                      ),
                    ),
                    if (week.stage != ProWeekStage.available)
                      Icon(Icons.chevron_right_rounded, size: 20, color: OmiColors.textDisabled),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
