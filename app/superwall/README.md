# In-app trial paywall for Superwall

The full-screen "Try free for 7 days" paywall, built with Superwall Framework. It ships through Superwall, not through the app: nothing in `app/lib`, the backend or a release changes. Test plan: [`product/experiments/in-app-trial-paywall.md`](../../product/experiments/in-app-trial-paywall.md).

![Opening and benefits](preview/motion.gif)

| Path | What it is |
|---|---|
| `paywalls/omi-pro-trial/` | The paywall. `messages/en.ts` holds the copy, `lib/offer.ts` the prices, `lib/motion.ts` the timing |
| `paywalls/omi-pro-trial/lib/options.ts` | One switch per platform: the size of the billed line |
| `paywalls/omi-pro-trial-android/` | The Android copy: same screen and source, its own settings. **Launches first** |
| `editor-backup/background.mp4` | The same motion as a video, for the visual editor. Only needed if the account can't use Framework paywalls |

## Handoff

| Asked for | Where it is |
|---|---|
| Code | React, TypeScript and plain CSS. No other libraries. Don't rebuild it in the visual editor |
| Finished screen | [All pictures](../../.agent-artifacts/ui-evidence/superwall-trial-paywall), and [Android](preview/android.png) |
| Fonts | None bundled. It uses the phone's own font: SF Pro on iOS, Roboto on Android |
| Images | No separate files. Omi's ring and the demo are drawn in code, and the fine grain is a small PNG inside `theme.css` |
| Reduced motion | Built in. The same code shows the finished screen, still. No separate file |
| Hidden preload | Handled in `lib/motion.ts`: the first frame holds until Superwall sends `paywall_open` |
| Prices | No amount is in the code. `lib/offer.ts` reads the `omi_*` values the app already sends |
| Buy button | `lib/buy.ts`: a purchase of `omi_pro_yearly` or `omi_pro_monthly` on iOS, the actions `omi_buy_yearly` or `omi_buy_monthly` on Android |

Prices and the buy button are already connected, from reading the app code. Neither has run against Omi's Superwall project, so check both. To change either, those two files are the only places.

## Launch

Omi's bot does these steps in Omi's own Superwall project, once Nik has approved the design and freed the slot: the agency's three-design test holds campaign 126677 today.

Needs Node and a login to Omi's Superwall organization. Run from `app/superwall/`.

1. `npm ci`, then `npx superwall login`.
2. `npx superwall dev` opens the preview. Prices are blank until the attributes below are added under Variables.
3. `npx superwall push --id omi-pro-trial -m "Omi Pro trial"`. `--id` keeps the Android copy out. Choose the iOS app, **58032**. This saves a version and does not change production. Commit the `superwall.lock` it writes.
4. In the dashboard, open the paywall on a test iPhone and run the phone checks below.
5. `npx superwall promote --id omi-pro-trial` makes that version the paywall's live one.
6. Add the audience filters below.
7. In campaign **126677** (`omi_paywall`), add this paywall as a variant and set its share to 90%, with 10% on the control: proposed, a frozen copy of "Omi Pro · Native trial · v1". **This is the step that shows it to people.** Adding a campaign's first variant without a share gives it 100%.

### Audience filters

Keep `omi_locale == "en"`: this paywall is English only. Leave out:

- readers in the sign-up paywall test, since Dec 22;
- readers who turned down the trial before that.

The app sends Superwall no attribute for either group, so each needs one set on the user first. Superwall doesn't know who owns an Omi: show the paywall to everyone eligible and read owners separately in PostHog.

### Larger billed line

Ready if Nik wants US$269.91 easier to see. In `lib/options.ts` set `ios` in `BILLED_LINE` to `"large"`, then push. Android already has it on. The line goes from 14 to 17 px with the amount in black. Nothing else moves. Left is the approved design, right is the option.

![Approved, and with the larger billed line](preview/billed-line-approved-and-larger.png)

Roll back: set the variant's share to 0, or `npx superwall promote --id omi-pro-trial --version <n>`. No app release.

## Android: launches first

The design is the same as iOS, in the phone's own font. One line differs: above the button it gives the amount, the charge date and the renewal, at the larger size.

![Android, Yearly and Monthly, opened on Dec 25](preview/android.png)

| | iOS | Android |
|---|---|---|
| Paywall | `omi-pro-trial` | `omi-pro-trial-android` |
| Superwall app | 58032 | 62018 |
| Buy buttons | purchase of `omi_pro_yearly`, `omi_pro_monthly` | custom actions `omi_buy_yearly`, `omi_buy_monthly` |
| Superwall records | who saw which design, and who bought | who saw which design. Buyers are matched through Stripe |
| Above the button | "Billed yearly at US$269.91. Cancel anytime." | "US$269.91 on Jan 1, then yearly. Cancel anytime." The date is today plus `omi_trial_days`, worked out at each opening (`lib/charge.ts`) |
| Leaving the yearly checkout | shows a monthly offer | that offer is off |

Launch steps, for Omi's side:

1. `npx superwall push --id omi-pro-trial-android -m "Omi Pro trial, Android"`. Choose the Android app, **62018**.
2. Make a test purchase on a real Android phone, both plans. Check that the close button clears the status bar and the links clear the navigation bar.
3. Leave checkout, press the back button to close the paywall, and open it again: the intro plays and Yearly is selected.
4. `npx superwall promote --id omi-pro-trial-android`.
5. Turn on the in-app slot (`omi_paywall`) in the Android app, with this design against a copy of today's screen. The copy of today's screen isn't in this package.

Prices are never typed in, so local prices come from Omi's server. A line that is too long for the phone shrinks to fit. Checked on both platforms with all 138 currencies in `backend/config/checkout_currency_format.json`, at realistic or larger amounts: none leaves the screen, and `₹24,993.00` fits at full size.

## Placements

| Placement | Use it? | Opens from |
|---|---|---|
| `omi_paywall` | **Yes** | Every in-app opener. `source` names it: `settings`, `usage_page`, `home_next_launch`, `free_cap`, `freemium_switch`, `aha_first_summary`, `chat_quota_exceeded`, `on_phone_banner` and others |
| `omi_onboarding_paywall` | No | After sign-up. It has its own test |
| `omi_checkout_abandoned` | No | After leaving the yearly checkout |
| `omi_cancel` | No | Cancel flow |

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
| Start 7-Day Free Trial, Yearly | purchase of product `omi_pro_yearly` (Android: action `omi_buy_yearly`) | Omi's Stripe checkout |
| Start 7-Day Free Trial, Monthly | purchase of product `omi_pro_monthly` (Android: action `omi_buy_monthly`) | Omi's Stripe checkout |
| Close | Superwall close (hidden if `omi_hard` is true) | |
| Restore | Superwall restore | Omi's own restore |
| Terms, Privacy | omi.me/pages/terms-of-service, omi.me/pages/privacy | |

"In 4 days, We remind you" is true today: the backend pushes a reminder when Stripe says the trial ends in three days (`backend/utils/trial_reminder.py`).

## Behavior

- Superwall loads paywalls early and hidden. The motion waits until Superwall reports the paywall open.
- Coming back from the Stripe checkout doesn't replay the opening. A new visit does, and starts on Yearly, also after closing with Android's back button.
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
| Billed line | 693, 18 | 14 regular #636366. Larger option: 691, 22, 17 regular, amount semibold black |
| Start 7-Day Free Trial | 731, 56 | side margins 16, black, radius 28, 17 semibold white |
| Renews automatically until cancelled in Settings. | 798, 16 | 12 regular #636366 |
| Terms, Privacy, Restore | 819, 16 | 12 regular #636366 |

4. Text uses the same names: `{{ user.omi_yearly_per_month }}`, `{{ user.omi_monthly_price }}`, `{{ user.omi_yearly_price }}`. Yearly selected by default. The button is a Purchase action on the selected product.

What it loses: tapping a benefit, the button and price joining the opening, Reduce Motion, and exact fit on iPhone SE. The trial dates and benefits are pixels in the video, so changing them means a new video. Lottie isn't included: it would need every text line redrawn as shapes, and the video is already exact.

## Phone checks before step 7

1. Open from Settings. The ring plays from its first frame and the motion is smooth.
2. Prices match the app's Plans page, Yearly and Monthly.
3. The primary CTA opens Stripe with 7 days free and the matching plan. Leave it: the paywall is still there and doesn't replay.
4. Close returns to where you were. Restore shows the app's own message.
5. Repeat with Reduce Motion on, and on the smallest iPhone you have.
