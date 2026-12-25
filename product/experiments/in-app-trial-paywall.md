# Pre-registration: in-app trial paywall

**Status: proposed 2026-12-25.** Not in Superwall, no share, nobody enrolled. Nik has not approved it.

**Summary**

| | |
|---|---|
| Audience | iOS readers on Free who can still get a trial, buy through Stripe and read English, less the two groups under Exclusions |
| Where | Every in-app opener of `omi_paywall`, first summary included. Not sign-up |
| Smallest lift that counts | +15% relative in paid |
| Judged on | Paid within 14 days of the first in-app paywall view |
| Split | 90% `treatment`, 10% `control` |
| Start date | Omi to fill in |
| Read date | Omi to fill in |
| Blocked by | The agency's three-design test, which holds this paywall slot. Nik has to free it |

**Question.** Does a paywall that leads with "free" and shows Pro working get more free readers to pay than today's
in-app paywall?

**Why.** Today's in-app paywall leads with the trial timeline and does not show what Pro does. Every in-app opener
shares the placement `omi_paywall`, so one design covers all of them without an app release.

**Arms** (Superwall campaign 126677, inside the `superwall-paywalls` share):
- `control`: proposed, a frozen copy of "Omi Pro · Native trial · v1", the control in the agency's test. Nik confirms.
- `treatment`: paywall `omi-pro-trial`, source in [`app/superwall/`](../../app/superwall/README.md). Same prices, same
  7-day trial, same Stripe checkout. Yearly is selected and shown per month first.

**Audience.** iOS readers on Free who can still get a trial, buy through Stripe and read English. In-app openers only.
Not the paywall after sign-up, which test 7 owns.
Superwall can't tell who owns an Omi, so everyone eligible sees it and owners are read separately in PostHog.

**Exclusions.** Superwall audience filters, added by Omi's bot when it pushes the paywall. Superwall can't pick out either
group exactly today, so both need a user attribute first:
- readers in the sign-up paywall test, since Dec 22;
- readers who turned down the trial before that. They are reserved for another test.

The baseline has to leave out the same two groups, or the before-and-after compares different readers.

**US$199 offers.** A popup with a year of Pro for US$199 starts Dec 26, and another runs Jan 1 to 5. Anyone who got a
US$199 offer stays out of both arms, or is counted separately.

**Not alongside Free minutes.** This test runs first. The Free minutes test (`home-balance-card`) starts after it ends.

**Primary metric.** Paid within 14 days of the first in-app paywall view, per exposed account. The result is judged on
this. 14 days matches Omi's own window.

**Omi's standard read.** Trial starts plus purchases within 14 days, per exposed account. Report both, side by side.

**Early read.** Trial started. **Guardrails.** Refunds, cancellations in the first 24 h, failed Pro grants,
`Superwall Paywall Fallback` under 5%.

**Exposure.** `Superwall Paywall Shown` with `experiment_id` and `variant_id`, kept in full. No new events. Count
readers, not opens: returning from checkout can log a second open.

**Split.** 90% `treatment`, 10% `control`, the shared rule.

**Read.** Before and after: `treatment` against the baseline measured on today's paywall, with the same metric and
audience. In-app volume is too low for a true A/B test. The 10% `control` is a live check: if it moves too, something
other than the paywall changed. The baseline is in the test spec, not in this public repo.

**Watch.** What else can move the read: the sign-up paywall without a close button changes who reaches the in-app one,
holiday sign-ups differ, and the baseline mixes several paywall designs.

**Decision rule.** Paid +15% or more over the baseline, and `control` did not rise as much: a win, ship to everyone. A
smaller gain still ships under the shared rules. Equal or lower: keep today's paywall. Stop early only for harm: broken
checkout, failed Pro grants, or trial starts below the baseline with the 95% interval entirely below zero.

**Rollback.** Set the treatment's share to 0 in campaign 126677. No app release.

**Needs Nik before it starts**
1. The slot in campaign 126677. The agency's three-design test holds all of it, and two tests can't share it.
2. The dark design. Omi's paywalls are light only today.
3. The price layout. "US$0 due today" is the largest line, then US$22.49/month, then "Billed yearly at
   US$269.91" in small type. [`superwall-paywalls.md`](superwall-paywalls.md) keeps the billed amount most prominent for
   App Review 3.1.2, so this needs an explicit yes. A version with only the billed line larger is
   ready: `BILLED_LINE` in `app/superwall/paywalls/omi-pro-trial/lib/options.ts`.
4. The control: a frozen copy of "Omi Pro · Native trial · v1", as Omi's bot suggests.

**Android goes first.** No test holds its in-app slot, so it doesn't wait for the agency's test. The plan above is for iOS;
this is what differs. The Android copy is `app/superwall/paywalls/omi-pro-trial-android`, same design.
- **Setup.** Turn on the in-app slot in Superwall's Android app 62018, with this design against a copy of today's screen.
  Omi's side makes a test purchase on a real Android phone first.
- **Buyers.** Superwall records who saw which design on Android, but not who bought. Match buyers through Stripe.
- **Prices.** They come from Omi's server, in local currency in 32 countries. The line above the button
  gives the full amount and the charge date at the size of the per-month price: "US$269.91 on Jan 1, then yearly. Cancel
  anytime." Monthly has the same line with its own price.
- **Home.** The Home trial page uses the same slot, and on iOS it overlaps the sign-up test. Leave it out of the main read
  and read it separately (`source = home_next_launch`).
- **Platforms.** Leaving checkout shows iOS readers a monthly offer that is off on Android. Read the two platforms
  separately first. Android needs its own baseline.

**Owner.** Goal: Conversion. Created 2026-12-25.
