// The sheet that offers the free Pro week. It opens by itself once, from Home's line, from
// recordings that wait for a plan and from a transcript this phone wrote.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:clock/clock.dart';
import 'package:provider/provider.dart';

import 'package:omi/pages/conversations/home/home_model.dart';
import 'package:omi/pages/paywall/paywall_pacing.dart';
import 'package:omi/pages/pro_week/pro_week_parts.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/experiments/pro_week_experiment.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/registry/events.g.dart';
import 'package:omi/utils/analytics/registry/typed_events.dart';
import 'package:omi/utils/l10n_extensions.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

/// Where the reader met the offer. [name] is what the server and analytics receive.
enum ProWeekGiftSource {
  appOpen('app_open', ProWeekShownSurface.appOpen, ProWeekChoiceSurface.appOpen),
  homeRow('home_row', ProWeekShownSurface.homeRow, ProWeekChoiceSurface.homeRow),
  waitingRecording('waiting_recording', ProWeekShownSurface.waitingRecording, ProWeekChoiceSurface.waitingRecording),
  phoneTranscript('phone_transcript', ProWeekShownSurface.phoneTranscript, ProWeekChoiceSurface.phoneTranscript);

  const ProWeekGiftSource(this.wireName, this.shown, this.choice);

  final String wireName;
  final ProWeekShownSurface shown;
  final ProWeekChoiceSurface choice;
}

/// Opens the offer. True once the week runs.
Future<bool> showProWeekGift(BuildContext context, ProWeekGiftSource source, {HomeLockedRow? waiting}) async {
  final started = await FreemiumSwitchHandler.runGuardedUpgradeFlow<bool>(context, () async {
    PaywallPacing.markShown();
    const TypedEvents().emit(ProWeekShown(surface: source.shown));
    final started = await showOmiSurfaceSheet<bool>(
      context: context,
      builder: (_) => ProWeekGiftSheet(source: source, waiting: waiting),
    );
    const TypedEvents().emit(ProWeekChoice(
      surface: source.choice,
      choice: started == true ? ProWeekChoiceChoice.startWeek : ProWeekChoiceChoice.dismissed,
    ));
    return started == true;
  });
  return started == true;
}

class ProWeekGiftSheet extends StatefulWidget {
  const ProWeekGiftSheet({super.key, required this.source, this.waiting});

  final ProWeekGiftSource source;

  /// The recordings [ProWeekGiftSource.waitingRecording] opened from.
  final HomeLockedRow? waiting;

  @override
  State<ProWeekGiftSheet> createState() => _ProWeekGiftSheetState();
}

class _ProWeekGiftSheetState extends State<ProWeekGiftSheet> {
  Future<void> _start() async {
    final usage = context.read<UsageProvider?>();
    final started = await ProWeekController.instance.start(widget.source.wireName);
    // The plan changed on the server whether or not this sheet is still open.
    if (started) unawaited(usage?.fetchSubscription(fresh: true));
    if (!mounted) return;
    if (!started) return OmiFeedback.error(context, context.l10n.anErrorOccurredTryAgain);
    _close(true);
  }

  void _close(bool started) {
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(started);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final waiting = widget.waiting;
    return OmiSheetScaffold(
      showCloseButton: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(OmiSpacing.xxs, OmiSpacing.xs, OmiSpacing.xxs, OmiSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...switch (widget.source) {
              ProWeekGiftSource.waitingRecording when waiting != null => _waiting(context, waiting),
              ProWeekGiftSource.phoneTranscript => _speakers(context),
              _ => _gift(context),
            },
            const SizedBox(height: OmiSpacing.md),
            OmiButton(
              key: const Key('pro_week_start'),
              label: l10n.proWeekStart,
              pill: true,
              expand: true,
              maxLines: null,
              onPressed: _start,
            ),
            OmiButton.tertiary(
              key: const Key('pro_week_not_now'),
              label: l10n.notNow,
              expand: true,
              onPressed: () => _close(false),
            ),
          ],
        ),
      ),
    );
  }

  static List<Widget> _gift(BuildContext context) {
    final l10n = context.l10n;
    final ends = OmiDateFormat.of(context).monthDay(clock.now().add(ProWeek.length));
    return [
      if (ProWeekExperiment.holiday)
        Padding(
          padding: const EdgeInsets.only(bottom: OmiSpacing.xs),
          child: Text(l10n.proWeekHoliday, style: OmiType.subhead.copyWith(color: OmiColors.textTertiary)),
        ),
      Semantics(header: true, child: Text(l10n.proWeekGiftTitle, style: OmiType.largeTitle.copyWith(height: 1.15))),
      const SizedBox(height: OmiSpacing.lg),
      ProWeekTable(
        heading: (l10n.proWeekWhatYouGet, l10n.free, l10n.proWeekName),
        rows: [
          (l10n.proWeekOmiCloud, l10n.proWeekHoursAMonth(ProWeekExperiment.freeHours), l10n.proWeekUnlimited),
          (l10n.proWeekVoices, l10n.proWeekEachTime, l10n.proWeekRemembered),
        ],
      ),
      const SizedBox(height: OmiSpacing.md),
      Text(l10n.proWeekEndsNote(ends), style: OmiType.subhead),
    ];
  }

  static List<Widget> _waiting(BuildContext context, HomeLockedRow row) {
    final l10n = context.l10n;
    final dates = OmiDateFormat.of(context);
    final recordings = <(DateTime, Duration)>[
      for (final c in row.conversations) (c.startedAt ?? c.createdAt, Duration(seconds: c.getDurationInSeconds())),
      for (final h in row.held) (DateTime.fromMillisecondsSinceEpoch(h.startedAt * 1000), Duration(seconds: h.seconds)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    // A length is stated only when every recording has one.
    final whole = row.more == 0 && recordings.every((r) => r.$2.inMinutes > 0);
    final total = recordings.fold(Duration.zero, (sum, r) => sum + r.$2);
    return [
      Semantics(header: true, child: Text(l10n.proWeekUnlock(row.count), style: OmiType.title1)),
      const SizedBox(height: OmiSpacing.xs),
      Text(
        whole ? l10n.proWeekKeptSafe(proWeekTime(l10n, total)) : l10n.homeLockedSubtitleNoPlans,
        style: OmiType.callout.copyWith(color: OmiColors.textTertiary),
      ),
      const SizedBox(height: OmiSpacing.md),
      for (final (at, length) in recordings.take(3))
        Padding(
          padding: const EdgeInsets.only(bottom: OmiSpacing.xs),
          child: DecoratedBox(
            decoration: BoxDecoration(color: OmiColors.surface2, borderRadius: OmiRadius.lgAll),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: OmiSpacing.md, vertical: OmiSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dates.weekdayDate(at.toLocal()),
                            style: OmiType.subhead.copyWith(fontWeight: FontWeight.w600)),
                        Text(dates.time(at.toLocal()), style: OmiType.footnote.copyWith(color: OmiColors.textTertiary)),
                      ],
                    ),
                  ),
                  if (length.inMinutes > 0)
                    Text(proWeekTime(l10n, length), style: OmiType.subhead.copyWith(color: OmiColors.textTertiary)),
                ],
              ),
            ),
          ),
        ),
      const SizedBox(height: OmiSpacing.xs),
      const _NoCard(),
    ];
  }

  static List<Widget> _speakers(BuildContext context) {
    final l10n = context.l10n;
    Widget line(String name, String text, Color avatar, Color onAvatar) => ProWeekExampleLine(
          name: name,
          text: text,
          avatar: avatar,
          onAvatar: onAvatar,
          nameColor: OmiColors.textTertiary,
          textColor: OmiColors.textPrimary,
        );
    return [
      DecoratedBox(
        decoration: BoxDecoration(color: OmiColors.surface2, borderRadius: OmiRadius.xlAll),
        child: Padding(
          padding: const EdgeInsets.all(OmiSpacing.md),
          child: Column(
            children: [
              line(l10n.proWeekExampleNames('dana'), l10n.proWeekExampleDana, OmiColors.accent, OmiColors.onAccent),
              const SizedBox(height: OmiSpacing.sm),
              line(l10n.you, l10n.proWeekExampleYou, OmiColors.surface3, OmiColors.textPrimary),
              const SizedBox(height: OmiSpacing.sm),
              line(l10n.proWeekExampleNames('marcus'), l10n.proWeekExampleMarcus, OmiColors.textTertiary,
                  OmiColors.surface1),
            ],
          ),
        ),
      ),
      const SizedBox(height: OmiSpacing.lg),
      Semantics(header: true, child: Text(l10n.proWeekSeeWho, style: OmiType.title1)),
      const SizedBox(height: OmiSpacing.xs),
      Text(l10n.proWeekNameOnce, style: OmiType.callout.copyWith(color: OmiColors.textTertiary)),
      const SizedBox(height: OmiSpacing.lg),
      const _NoCard(),
    ];
  }
}

/// "No card needed. Ends by itself after 7 days."
class _NoCard extends StatelessWidget {
  const _NoCard();

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: '${context.l10n.proWeekNoCardNeeded} ', style: const TextStyle(fontWeight: FontWeight.w600)),
          TextSpan(text: context.l10n.proWeekEndsByItself),
        ]),
        textAlign: TextAlign.center,
        style: OmiType.subhead,
      );
}
