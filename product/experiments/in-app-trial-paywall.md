# Pre-registration: in-app trial paywall

**Status: proposed 2026-12-25.** Not in Superwall, no share, nobody enrolled. Nik has not approved it.

**Question.** Does a paywall that leads with "free" and shows Pro working get more free readers to pay than today's
in-app paywall?

**Why.** Today's in-app paywall leads with the trial timeline and does not show what Pro does. Every in-app opener
shares the placement `omi_paywall`, so one design covers all of them without an app release.

**Arms** (Superwall campaign 124075, inside the `superwall-paywalls` share):
- `control`: one named design that runs today. Superwall ran several; pick one and pause the rest.
- `treatment`: paywall `omi-pro-trial`, source in [`app/superwall/`](../../app/superwall/README.md). Same prices, same
  7-day trial, same Stripe checkout. Yearly is selected and shown per month first.

**Audience.** iOS readers on Free who can still get a trial, buy through Stripe and read English. In-app openers only.
Not the paywall after sign-up, which test 7 owns.

**Exclusions.** Accounts sent the US$199 first-year offers while this runs: leave them out of both arms or report them apart.

**Primary metric.** Paid within 9 days of the first in-app paywall view, per exposed account.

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

**Decision rule.** Paid above the baseline, and `control` did not rise as much: ship to everyone, as the shared rules
say. Equal or lower: keep today's paywall. Stop early only for harm: broken checkout, failed Pro grants, or trial starts
below the baseline with the 95% interval entirely below zero.

**Rollback.** Set the treatment's share to 0 in campaign 124075. No app release.

**Needs Nik before it starts**
1. The design and the price layout. "US$0 due today" is the largest line, then US$22.49/month, then "Billed yearly at
   US$269.91" in small type. [`superwall-paywalls.md`](superwall-paywalls.md) keeps the billed amount most prominent for
   App Review 3.1.2, so this needs an explicit yes.
2. Which current design is control.
3. The agency's slot in campaign 124075, so two tests don't share it.

**Owner.** Goal: Conversion. Created 2026-12-25.
