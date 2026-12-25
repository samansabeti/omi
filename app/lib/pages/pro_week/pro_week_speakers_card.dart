import 'dart:async';

import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import 'package:omi/pages/pro_week/pro_week_gift_sheet.dart';
import 'package:omi/pages/pro_week/pro_week_line.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/l10n_extensions.dart';

/// Above a transcript this phone wrote, which has no speakers: "Who said what?" and Try Free. Only
/// while the reader can still start the free Pro week.
class ProWeekSpeakersCard extends StatelessWidget {
  const ProWeekSpeakersCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ProWeekController.instance,
        builder: (context, _) {
          final sells = context.select<UsageProvider?, bool>(ProWeekPrompt.sells);
          if (!sells || !ProWeekController.instance.available) return const SizedBox.shrink();
          final l10n = context.l10n;
          void open() => unawaited(showProWeekGift(context, ProWeekGiftSource.phoneTranscript));
          return Padding(
            padding: const EdgeInsets.only(bottom: OmiSpacing.md),
            child: Material(
              key: const Key('pro_week_speakers_card'),
              color: OmiColors.surface1,
              borderRadius: OmiRadius.xlAll,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.proWeekWhoSaidWhat, style: OmiType.subhead.copyWith(fontWeight: FontWeight.w600)),
                            Text(l10n.proWeekCloudCanTell,
                                style: OmiType.footnote.copyWith(color: OmiColors.textTertiary)),
                          ],
                        ),
                      ),
                      const SizedBox(width: OmiSpacing.sm),
                      OmiButton(
                        key: const Key('pro_week_try_free'),
                        label: l10n.proWeekTryFree,
                        size: OmiButtonSize.compact,
                        pill: true,
                        onPressed: open,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}
