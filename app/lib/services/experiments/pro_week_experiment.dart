// The arm of the free Pro week test and the settings its server rule may send, each with the
// default this build shows without one.

import 'package:omi/services/experiments/server_experiments.dart';

/// One free week of Omi Pro, no card, for a free device owner who never had a trial
/// (`product/experiments/pro-week.md`).
///
/// The server assigns the arm, records the exposure and gives the week. Without a rule in the Omi
/// flag store nobody is enrolled and the app stays as it is.
abstract final class ProWeekExperiment {
  static const enabledFlag = 'pro-week';
  static const control = 'control';
  static const test = 'test';

  /// The free plan's cloud hours a month, as the screens state them.
  static const freeHours = 5;

  static bool get inTest =>
      ServerExperiments.instance.arm(enabledFlag, fallback: control, known: const {control, test}) == test;

  /// The gift sheet's "A holiday gift from Omi". Turn it off once the holidays are over.
  static bool get holiday => ServerExperiments.instance.value<bool>(enabledFlag, 'holiday', fallback: true);

  /// Days Home keeps "Back on Free" after the week ended.
  static int get afterDays => ServerExperiments.instance.value<int>(enabledFlag, 'after_days', fallback: 7);
}
