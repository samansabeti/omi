// The example conversation in the balance sheet: what Omi Pro writes, over what this phone writes
// once the free minutes are used up.

import 'package:flutter/material.dart';

import 'package:omi/pages/home/widgets/home_balance_light.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/l10n_extensions.dart';

/// One made-up conversation twice: as Omi Pro writes it, with names, over what this phone writes once
/// the minutes are used up, one unnamed speaker with misheard words.
///
/// The misheard line only works in the language it was written in, so [supports] is English only.
class HomeBalanceVisual extends StatelessWidget {
  const HomeBalanceVisual({super.key, required this.phoneTitle});

  /// Heads the phone's half: when it writes like this.
  final String phoneTitle;

  static bool supports(BuildContext context) => Localizations.localeOf(context).languageCode == 'en';

  static const _radius = BorderRadius.all(Radius.circular(28));

  /// Omi Pro's half is dark in both appearances.
  static const _dark = OmiPalette.dark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = OmiColors.textTertiary;
    return DecoratedBox(
      decoration: BoxDecoration(color: OmiColors.surface2, borderRadius: _radius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: _radius,
              gradient: homeBalanceLight(0.7, reach: const Size(1.2, 0.95)),
            ),
            child: _Half(
              title: l10n.omiProPlanName,
              titleColor: _dark.textPrimary,
              pill: l10n.homeBalanceUnlimited,
              pillColor: _dark.accent,
              pillTextColor: _dark.onAccent,
              lines: [
                _Line(
                  name: l10n.homeBalanceExampleFirstName,
                  text: l10n.homeBalanceExampleFirstLine,
                  color: OmiColors.categorical[0],
                ),
                _Line(
                  name: l10n.homeBalanceExampleSecondName,
                  text: l10n.homeBalanceExampleSecondLine,
                  color: OmiColors.categorical[1],
                ),
                _Line(name: l10n.you, text: l10n.homeBalanceExampleThirdLine, color: _dark.textTertiary),
              ],
            ),
          ),
          _Half(
            title: phoneTitle,
            titleColor: muted,
            pill: l10n.homeBalanceBasic,
            pillColor: OmiColors.surface3,
            pillTextColor: muted,
            lines: [
              _Line(
                name: l10n.unnamedSpeakerLabel,
                text: l10n.homeBalanceExampleBasic,
                color: OmiColors.surface3,
                named: false,
              ),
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
    required this.titleColor,
    required this.pill,
    required this.pillColor,
    required this.pillTextColor,
    required this.lines,
  });

  final String title;
  final Color titleColor;
  final String pill;
  final Color pillColor;
  final Color pillTextColor;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: OmiType.headline.copyWith(color: titleColor))),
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
            for (final line in lines) Padding(padding: const EdgeInsets.only(top: OmiSpacing.sm), child: line),
          ],
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.name, required this.text, required this.color, this.named = true});

  final String name;
  final String text;
  final Color color;

  /// False: an unnamed speaker, all grey and without an initial.
  final bool named;

  @override
  Widget build(BuildContext context) {
    const dark = OmiPalette.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 15,
            backgroundColor: color,
            child: named
                ? Text(
                    name.characters.first,
                    textScaler: TextScaler.noScaling,
                    style: OmiType.footnote.copyWith(color: dark.textPrimary, fontWeight: FontWeight.w600),
                  )
                : null,
          ),
        ),
        const SizedBox(width: OmiSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: OmiType.footnote.copyWith(
                  color: named ? dark.textSecondary : OmiColors.textTertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(text, style: OmiType.callout.copyWith(color: named ? dark.textPrimary : OmiColors.textTertiary)),
            ],
          ),
        ),
      ],
    );
  }
}
