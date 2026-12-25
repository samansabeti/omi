# Free-minutes balance on Home

A free owner learns about the 300 free cloud minutes when they are gone. This test puts the balance on
Home all month: the minutes left, a bar that shrinks, the reset date and Upgrade. At the limit the same
sheet opens by itself in place of today's limit sheet, and a push brings the owner back to it.

**Not started and not approved.** No rule exists, so nobody is enrolled. Nik decides the
audience and the trial and price in the sheet, with each screen shown first.

| | |
|---|---|
| Key | `home-balance-card`, assigned by the server ([how](README.md#start-a-server-assigned-experiment)) |
| Audience | free accounts with an Omi, new and existing, on iOS, whose phone does not already transcribe for itself. Android code is ready; leave it out of the rule |
| `control` | today's Home, today's limit sheet, no limit push |
| `test` | the card between the Home/Tasks tabs and Today, at every balance from the full month to 0; its sheet at the limit; a push at the limit |
| Split | 90% `test`, 10% `control`, the [shared rule](README.md#shared-rules) |

## What the test arm sees

- **Card.** The dark surface with a blue light that the sheet's Omi Pro example uses: the minutes left and
  Upgrade, a bar, then "Free plan" and the reset date. The light and the bar shrink with every minute
  used. At `low_minutes` or fewer the number and the bar turn to the warning colour. At 0 the light is
  out, the bar is empty and only the number is red. "Free plan" reads "On basic transcription" once this
  phone has taken over.
- **Full, then thin.** Each time the app comes to the front the card is full for `full_seconds`, then moves
  in about half a second to a thin bar with the minutes left and no Upgrade. A swipe up or sideways does
  it at once. The thin bar stays: the balance is the thing being tested. A tap on either form opens the
  sheet. It does not move while the reader is further down the list.
- **Sheet.** One layout before and after the limit: the balance, one example conversation with Omi Pro and
  on this phone, and the primary button. The phone's half reads "At 0 minutes" before the limit, "This
  phone" at it and "Right now" once the phone has taken over. Readers in other languages, or whose phone
  does not transcribe, get a list of what Omi Pro adds instead.
- **At the limit.** The sheet asks "Choose how to keep transcribing until Jan 1." and adds "Transcribe on
  this phone" under the price, for a phone that can. It is the same sheet from the card and the push, and
  opens by itself wherever today's limit sheet would. It waits until the app is on screen, goes before
  announcements, and stays due until it has been seen that UTC month. It still waits for a phone
  recording, a call or a firmware update to end. The automatic move to phone transcription is the same in
  both arms.
- **Push.** "Your 5 free hours are used", then "Keep going with 7 days of Omi Pro free.", once per
  account and UTC month, 08:00 to 22:00 local time (`backend/utils/free_limit_push.py`). A tap opens the sheet
  (`/free-limit`), also a second time. It is sent only while a live recording is running, so a limit reached
  by an upload sends none. English only. An account that cannot start a trial reads "Keep going with Omi
  Pro."
- **Primary button.** "Try Unlimited Free" for a reader who can still get one, else "Upgrade to Omi
  Pro". The line under it states the trial and leads the price with the monthly
  figure: "7 days free, then US$22.49/mo, US$269.91 billed yearly".
  It opens Omi's own checkout, not the Superwall paywall that serves every other opener. When no price has
  loaded it opens the usual paywall.
- **Not shown** to paid plans, accounts with a payment issue, unlimited cloud from a first pairing or a
  credit, or a plan without monthly cloud minutes.
- Today's rows step aside while the card shows: "150 of 300 free minutes used" and "Transcribing on this
  phone". `control` keeps both.

## Why

- **The balance is invisible until it is gone.** Most free owners who use Home never reach the limit
  sheet, so they never meet the limit as a reason to upgrade. Home's December warning drew taps but had
  no control group, so it is a reason to test and not a result.
- **The full card would be too much all day.** It is the strongest thing on Home, so it makes the offer once
  and gets out of the way, while the number stays in view.
- **Today's sheet does little at the limit.** Few of the people who see it tap Upgrade.
- **It can be missed.** The app marks the sheet as offered when it is queued, not when it is seen, and
  a limit reached with the phone in a pocket had no push on the free plan.
- **One test, not two.** Most people who reach the limit also use Home, so separate tests would run on the
  same people.
- **The phone exit stays** because `control` has it: the test asks whether a better ask wins, not whether
  removing the free way out does.

## Open

- **The free minutes themselves.** The code that ends the 300 free cloud minutes is merged and off (#28351,
  `CLOUD_ADMISSION_GATE_ENABLED`; copy in #28347 and #29768). Once it is on, an account without monthly cloud
  minutes (`monthly_cloud_minutes: false`) sees no card. The test depends on Nik keeping the minutes while it
  runs. Settle this before the start.
- **Order.** The new paywall test runs first. The two do not overlap.
- **The US$199 first-year offer popup.** People who see it are left out of the read or read separately: it
  changes the price they compare with. The rule cannot leave them out, so this happens in the analysis.
- **Who `--audience owners` reaches.** It means an Omi pairing or an Omi recording on the account. It leaves
  out people who reach the limit with no device connected, and can leave out owners of other brands'
  devices.

## People already on phone transcription

They are in neither arm. The phone choice outlives the monthly reset, so their balance would stay full and
never move. The server does not know the phone's setting, so the app decides (`HomeBalanceExperiment.mayJoin`):
a phone that transcribes for itself, by that choice or with the reader's own provider, does not ask for an
arm. No arm is stored and no exposure is recorded.

- An account that already has an arm keeps it when its phone takes over at the limit. That happens in both
  arms and is part of the result.
- A phone that goes back to Omi's cloud joins the next time the app asks.
- The setting is per phone. An account that also uses a second phone on the cloud joins from that one.
- `experiment-preview` counts accounts on the server, so it includes these people and reads high.

## Payload of `test`

| Field | Default | Changes |
|---|---|---|
| `low_minutes` | 30 | where the warning colour starts |
| `full_seconds` | 3 | how long the card stays full; 0 keeps it thin |
| `full_every_minutes` | 0 | the least minutes between two full cards; 0 is each time the app comes to the front, 1440 about once a day |
| `sheet_visual` | true | false: the list of benefits instead of the example conversation |
| `push` | true | false: no push at the limit |

## Measurement

- **Exposure:** the server's `$feature_flag_called`, once per account and kept in full. It is sent when the
  app loads and the account is in the audience, not when the card is drawn.
- **Primary:** paid subscription within 9 days of exposure, per exposed account.
- **Guardrails:** trial starts, trial-to-paid, revenue per exposed account, refunds.
- **Tap:** `Paywall Opened` with `source = home_balance`; then `Upgrade Plan Selected` and `Checkout
  Opened` with the same source, and `Billing Subscription Started`. All are kept in full.
- **At the limit:** the same steps with `source = free_cap`, or `free_limit_push` from the push, against
  `free_cap` in `control`. `Free Cap Sheet Choice` counts the choice in both arms (2% sample).
- **Detail:** `Plan Balance Card Shown` and `Plan Balance Sheet Choice` carry the balance state. They stay
  at the 2% sample until David Zhang signs a keep-list row in `contracts/analytics/posthog.json`.
- **Size:** the baseline is in the spec.
- **Read:** a before-and-after comparison, the `test` period against the measured baseline, with the 10%
  `control` as a concurrent check. Volume is too low for a true A/B test, and anything else that launches in
  the period moves the result too.
- **One arm:** the card, the limit sheet and the push ship together, so a win does not say which of them did
  it; the sources above show where checkouts started.

## Start

```bash
python scripts/omi_flags.py --project based-hardware --database omi-flags experiment-start home-balance-card \
  --arms control=10 test=90 --audience owners --plans free --min-build ios=<first build with the card> \
  --data-project based-hardware --data-database omi-uc1 \
  --accept-not-live "the app reads this key through ServerExperiments" --reason "<who approved, why>"
```

The push needs the backend deployed before the rule exists. `--min-build` keeps the test on iOS: with only
`ios` in it, no Android account is assigned. `--platforms` is refused for this key, because the backend reads it
too. It also matters for the push, which would otherwise enrol builds that cannot show the sheet.
