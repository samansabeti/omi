// The arm of the free-minutes balance test on Home and the settings its server rule may send, each
// with the default this build shows without one.

import 'package:omi/backend/preferences.dart';
import 'package:omi/services/experiments/server_experiments.dart';

/// Home's free-minutes balance card, and its sheet at the free limit, against today's Home and limit
/// sheet (`product/experiments/home-balance-card.md`).
///
/// The server assigns the arm and records the exposure. Without a rule in the Omi flag store nobody
/// is enrolled and Home stays as it is. The `test` arm's payload may change [lowMinutes],
/// [fullSeconds], [fullEveryMinutes] and [sheetVisual] without an app build; its `push` is read by the server alone.
abstract final class HomeBalanceExperiment {
  static const enabledFlag = 'home-balance-card';
  static const control = 'control';
  static const test = 'test';

  static const defaultLowMinutes = 30;
  static const defaultFullSeconds = 3;

  /// Whether this phone may join. A phone that already transcribes for itself, by the free plan's phone
  /// choice or the reader's own provider, uses no cloud minutes: its balance would never move. It asks
  /// for no arm, so it is in neither. An account that already has an arm keeps it when its phone takes
  /// over later ([ServerExperiments]).
  static bool get mayJoin => !SharedPreferencesUtil().customSttConfig.isEnabled;

  static bool get showsCard =>
      ServerExperiments.instance.arm(enabledFlag, fallback: control, known: const {control, test}) == test;

  /// At this many minutes left or fewer, the number and the bar turn to the warning colour.
  static int get lowMinutes =>
      ServerExperiments.instance.value<int>(enabledFlag, 'low_minutes', fallback: defaultLowMinutes);

  /// How long Home's card stays full before it shrinks to the thin bar; 0 keeps it thin.
  static int get fullSeconds =>
      ServerExperiments.instance.value<int>(enabledFlag, 'full_seconds', fallback: defaultFullSeconds);

  /// The least minutes between two full cards; 0 shows it full each time the app comes to the front,
  /// 1440 about once a day.
  static int get fullEveryMinutes =>
      ServerExperiments.instance.value<int>(enabledFlag, 'full_every_minutes', fallback: 0);

  /// The sheet shows one conversation with and without Omi Pro; false: a list of what
  /// Omi Pro adds.
  static bool get sheetVisual => ServerExperiments.instance.value<bool>(enabledFlag, 'sheet_visual', fallback: true);
}
