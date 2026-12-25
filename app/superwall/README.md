# In-app trial paywall for Superwall

The full-screen "Try free for 7 days" paywall, built with Superwall Framework. It ships through Superwall, not through the app: nothing in `app/lib`, the backend or a release changes. Test plan: [`product/experiments/in-app-trial-paywall.md`](../../product/experiments/in-app-trial-paywall.md).

![Opening and benefits](preview/motion.gif)

| Path | What it is |
|---|---|
| `paywalls/omi-pro-trial/` | The paywall. `messages/en.ts` holds the copy, `lib/offer.ts` the prices, `lib/motion.ts` the timing |
| `editor-backup/background.mp4` | The same motion as a video, for the visual editor. Only needed if the account can't use Framework paywalls |

## Launch

Needs Node and a login to Omi's Superwall organization. Run from `app/superwall/`.

1. `npm ci`, then `npx superwall login`.
2. `npx superwall dev` opens the preview. Prices are blank until the attributes below are added under Variables.
3. `npx superwall push -m "Omi Pro trial"`. Choose the iOS app, **58032**. This saves a version and does not change production. Commit the `superwall.lock` it writes.
4. In the dashboard, open the paywall on a test iPhone and run the phone checks below.
5. `npx superwall promote --id omi-pro-trial` makes that version the paywall's live one.
6. In campaign **124075** (`omi_paywall`), add this paywall as a variant and set its share to 90%, with 10% on the control. **This is the step that shows it to people.** Adding a campaign's first variant without a share gives it 100%.

Roll back: set the variant's share to 0, or `npx superwall promote --id omi-pro-trial --version <n>`. No app release.

## Placements

| Placement | Use it? | Opens from |
|---|---|---|
| `omi_paywall` | **Yes** | Every in-app opener. `source` names it: `settings`, `usage_page`, `home_next_launch`, `free_cap`, `freemium_switch`, `aha_first_summary`, `chat_quota_exceeded`, `on_phone_banner` and others |
| `omi_onboarding_paywall` | No | After sign-up. It has its own test |
| `omi_checkout_abandoned` | No | After leaving the yearly checkout |
| `omi_cancel` | No | Cancel flow |

Keep the campaign's `omi_locale == "en"` filter. This paywall is English only.

## What each part is wired to

The app already sends all of these, as placement params and as user attributes. No price is typed into the paywall.

| On screen | Bound to | Today |
|---|---|---|
| "US$0 due today" | zero, in the format of omi_yearly_price | US$0 |
| "then US$22.49/month", Yearly | omi_yearly_per_month | US$22.49 |
| Crossed-out price, Yearly; price, Monthly | omi_monthly_price | US$29.99 |
| "Billed yearly at US$269.91" | omi_yearly_price | US$269.91 |
| "Save 25%" | omi_yearly_saving_percent | 25 |
| "for 7 days", day labels | omi_trial_days | 7 |
| Start 7-Day Free Trial, Yearly | purchase of product `omi_pro_yearly` | Omi's Stripe checkout |
| Start 7-Day Free Trial, Monthly | purchase of product `omi_pro_monthly` | Omi's Stripe checkout |
| Close | Superwall close (hidden if `omi_hard` is true) | |
| Restore | Superwall restore | Omi's own restore |
| Terms, Privacy | omi.me/pages/terms-of-service, omi.me/pages/privacy | |

"In 4 days, We remind you" is true today: the backend pushes a reminder when Stripe says the trial ends in three days (`backend/utils/trial_reminder.py`).

## Behavior

- Superwall loads paywalls early and hidden. The motion waits until Superwall reports the paywall open.
- Coming back from the Stripe checkout doesn't replay the opening. A new visit does, and starts on Yearly.
- Reduce Motion shows the finished screen, still.
- Scales to every iPhone. On the SE the headline takes one line, and the logo and the benefit sublines are left out.

## Editor backup: steps

1. New paywall, full screen, background #050609, scrolling off.
2. Add `editor-backup/background.mp4` as a full-screen video at the back. Autoplay, Loop and Muted on, Controls off. Turn on Cache on Device. It is 33 s and 4.7 MB, longer than Superwall advises (3 to 10 s), because a shorter loop replays the opening too often.
3. Build these natively over it, at a width of 402:

| Part | Position (top, height) | Style |
|---|---|---|
| Close | right 16, top 62, 36 round | white X on white at 14% |
| Monthly / Yearly | 566, 40 | 316 wide, #f2f2f7, white thumb 154 x 32. "Save 25%" badge: 22 high, #ffd9a3, 13 semibold #2b1a00 |
| US$0 due today | 620, 46 | 40 bold, tracking -1.2 |
| Price line | 668, 22 | 17 regular #636366, price semibold black, old price crossed out |
| Billed line | 693, 18 | 14 regular #636366 |
| Start 7-Day Free Trial | 731, 56 | side margins 16, black, radius 28, 17 semibold white |
| Renews automatically until cancelled in Settings. | 798, 16 | 12 regular #636366 |
| Terms, Privacy, Restore | 819, 16 | 12 regular #636366 |

4. Text uses the same names: `{{ user.omi_yearly_per_month }}`, `{{ user.omi_monthly_price }}`, `{{ user.omi_yearly_price }}`. Yearly selected by default. The button is a Purchase action on the selected product.

What it loses: tapping a benefit, the button and price joining the opening, Reduce Motion, and exact fit on iPhone SE. The trial dates and benefits are pixels in the video, so changing them means a new video. Lottie isn't included: it would need every text line redrawn as shapes, and the video is already exact.

## Phone checks before step 6

1. Open from Settings. The ring plays from its first frame and the motion is smooth.
2. Prices match the app's Plans page, Yearly and Monthly.
3. The primary CTA opens Stripe with 7 days free and the matching plan. Leave it: the paywall is still there and doesn't replay.
4. Close returns to where you were. Restore shows the app's own message.
5. Repeat with Reduce Motion on, and on the smallest iPhone you have.
