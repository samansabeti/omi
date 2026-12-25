# Free limit sheet

When a free account's 300 cloud minutes run out, a sheet offers Omi Pro or transcription on this phone.
Few people upgrade from it, and it can open while the app is in the background and use up its one showing
of the month. This test replaces it, in the same place, with a sheet that shows what each choice writes,
starts checkout directly, and has a push that opens it.

**Not started and not approved.** No rule exists, so nobody is enrolled and no push is sent. Nik decides
the split, the arms that run, and the trial and price in the sheet, with each screen in front of him.

| | |
|---|---|
| Key | `free-limit-sheet`, assigned by the server ([how](README.md#start-a-server-assigned-experiment)) |
| Audience | free accounts on iOS whose monthly minutes run out. Android code is ready; leave it out of the rule |
| `control` | today's sheet, the automatic move to phone transcription, no push |
| `two_ways` | the new sheet with Omi Pro and this phone; the automatic move stays |
| `pro_only` | the new sheet with Omi Pro only; no automatic move, so new recordings wait on the server |
| Split | `control` and `two_ways` at 50/50 proposed. The [shared rule](README.md#shared-rules) is 90% test, 10% control |

The rule's weights name the arms that run. Leave `pro_only` out to test the new sheet alone; add it, or run
it against `control`, to test the sheet without the phone.

## Who joins, and when

An account joins when it reaches the limit, not when it opens the app: the app asks for this key only then
(`ServerExperiments.join`), and the server asks when a live recording runs out of minutes. The first of the
two enrols the account and sends the exposure; it keeps its arm in later months.

Left out: paid plans, an account whose first charge was declined, a credit or pairing window that still pays
for the cloud, and an account already on phone transcription from an earlier month.

## What the new arms see

- **Sheet.** "5h of 5h used this month", then one short conversation as Omi Pro writes it and as this phone
  writes it. `pro_only` shows waiting recordings instead of the phone. The example is English; other
  languages see the same sheet without it.
- **Primary button.** "Start my 7-day free trial" for a reader who can still get one, else "Upgrade to Omi
  Pro" with the price. It opens Omi's own checkout, not the Superwall paywall. A checkout they leave returns
  to the sheet. When no price has loaded it opens the usual paywall.
- **When.** It waits until the app is on screen, goes before announcements, and stays due until it has been
  seen that month. It still waits for a phone recording, a call or a firmware update to end.
- **Push.** "Your 5 free hours are used", once per account and UTC month, 08:00 to 22:00 local time. It is
  sent only while a live recording is running, so a limit reached by an upload, or at night with no
  recording after 08:00, sends none. English only. The tap opens the sheet, also a second time.
- **Home.** In `pro_only` the row reads "Keep transcribing with Omi Pro".

In `pro_only` a reader can still turn on phone transcription in Settings. If the arm does not arrive within
two seconds, that recording and that showing behave as `control`.

## Payload

`{"push": false}` on `two_ways` or `pro_only` turns that arm's push off.

## Measurement

- **Exposure:** the server's `$feature_flag_called`, once per account and kept in full.
- **Primary:** paid subscription within 9 days of exposure, per exposed account.
- **Guardrails:** trial starts, trial-to-paid, revenue per exposed account, refunds, and recording in the 14
  days after exposure (in `pro_only`, recordings that wait and are never transcribed).
- **Steps:** `Paywall Opened` with `source = free_cap` (`free_limit_push` from the push), `Checkout Opened`
  with the same source, `Billing Subscription Started`. All are kept in full.
- **Detail:** `Free Cap Sheet Choice` stays at the 2% sample until David Zhang signs a keep-list row in
  `contracts/analytics/posthog.json`.
- **Size:** the baseline and sample size are in the spec. A third arm needs a longer
  run. Accounts already on phone transcription are left out, so the flow will be lower.

## Start

```bash
python scripts/omi_flags.py --project based-hardware --database omi-flags experiment-start free-limit-sheet \
  --arms control=50 two_ways=50 --plans free --platforms ios --min-build ios=<first build with the sheet> \
  --data-project based-hardware --data-database omi-uc1 \
  --accept-not-live "the app reads this key through ServerExperiments" --reason "<who approved, why>"
```

`--min-build` matters: the server push would otherwise enrol builds that cannot show the sheet.
