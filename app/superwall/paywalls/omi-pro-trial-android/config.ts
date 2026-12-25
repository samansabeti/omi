import { definePaywall } from "superwall/config";

/**
 * The Android copy of omi-pro-trial: same screen, same source, its own dashboard paywall.
 *
 * It lists no products on purpose. superwallkit_flutter refuses Omi's custom store products on
 * Android, so the button fires `omi_buy_yearly` or `omi_buy_monthly` and the app opens its own
 * Stripe checkout (SuperwallPaywallActions in superwall_service.dart). See lib/buy.ts.
 */
export default definePaywall({
  name: "Omi Pro trial (motion), Android",
  platforms: ["android"],
  presentation: { style: "fullscreen" },
  background: "#050609",
  featureGating: "nonGated",
  insets: "none",
  scrollEnabled: false,
});
