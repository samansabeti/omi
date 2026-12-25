# Free Pro week

Free device owners who never had a trial know Omi Pro only from paywalls. This test gives them one week
of it, no card, and shows what changed when it ends.

**Not started and not approved.** No rule exists, so nobody is enrolled and nobody can start a week.
Nik decides the free grant, the terms, the split and each screen first.

| | |
|---|---|
| Key | `pro-week`, assigned by the server ([how](README.md#start-a-server-assigned-experiment)) |
| Audience | free accounts that recorded with an Omi in the last 30 days and never had a trial, a plan, a prepaid code or an order grant, on iOS |
| `control` | today's app |
| `test` | the offer, the week and the screens below |
| Split | 50/50 proposed. The [shared rule](README.md#shared-rules) is 90% test, 10% control |

## The week

- 7 days of Omi Pro from the tap on Start Free Week, once per account, ever. No card, nothing to cancel.
- The server gives it (`POST /v1/users/me/pro-week/start`) and only to an account on the test arm that never
  subscribed. It is an expiring `subscription_promo`, as for prepaid months, so every Pro check already
  honours it and Free returns by itself.
- Waiting recordings are released as for any new plan: part at once, the rest at the plan's daily pace.
- Switching the rule off stops new weeks. A running week keeps its promised end.
- The week was the trial: afterwards the account sees the full price and no 7-day card trial.

## What the test arm sees

- **Offer.** Opens by itself once, on the next app open. After Not Now, Home keeps one line, "Your free Pro
  week".
- **Moments of need.** Unlock on waiting recordings, and "Who said what?" above a transcript this phone
  wrote, open the same offer with their own reason. The monthly limit sheet is unchanged.
- **During the week.** Home's line counts the days and opens the week sheet with Keep Omi Pro.
- **Last 24 hours.** A black page with the hours used opens once by itself, and from Home's line.
- **After.** "Back on Free" stays on Home for `after_days` and opens the comparison with Get Omi Pro.
- Keep and Get Omi Pro open Omi's own checkout at the yearly price, not the Superwall paywall.

Copy is English only until Nik approves it; other languages fall back to English. Translate before
adding languages other than English to the audience.

## Payload of `test`

| Field | Default | Changes |
|---|---|---|
| `holiday` | true | false: no "A holiday gift from Omi" |
| `after_days` | 7 | days Home keeps "Back on Free" |

## Measurement

- **Exposure:** the server's `$feature_flag_called`, once per account and kept in full. It is sent when the
  app loads and the account is in the audience.
- **Primary:** paid subscription within 21 days of exposure, per exposed account: a 7-day week plus time to
  decide.
- **Guardrails:** revenue per exposed account, refunds, cloud transcription cost, recording in the two weeks after.
- **Weeks given:** `users/{uid}.pro_week` (exact).
- **Tap:** `Paywall Opened` with `source = pro_week`, then `Checkout Opened` with the same source and `Billing
  Subscription Started`, all kept in full.
- **Detail:** `Pro Week Shown` and `Pro Week Choice` carry the screen. They stay at the 2% sample until David
  Zhang signs a keep-list row in `contracts/analytics/posthog.json`.
- **Size:** the baseline and sample size are in the spec. The audience is a one-time pool.

## Known limits

- Minutes recorded in the week count toward the month's 300 free minutes. A week that ends mid-month can land
  on Free with none left, although the screens say "5 hours a month".
- `--audience wearers` proves Omi recordings only. Owners who record with another brand are not found.
- Accounts on the US$199 first-year popup lists (Dec 26 to 31, Jan 1 to 5) should go on the rule's deny list.

## Start

```bash
python scripts/omi_flags.py --project based-hardware --database omi-flags experiment-start pro-week \
  --arms control=50 test=50 --audience wearers --days 30 --plans free --never-subscribed --platforms ios \
  --min-build ios=<first build with the week> \
  --data-project based-hardware --data-database omi-uc1 \
  --accept-not-live "the app reads this key through ServerExperiments" --reason "<who approved, why>"
```

QA: `--override <uid>=test` lets one account start a week without counting it.
