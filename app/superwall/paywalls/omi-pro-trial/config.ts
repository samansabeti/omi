import { definePaywall } from "superwall/config";

export default definePaywall({
  name: "Omi Pro trial (motion)",

  /** iOS only. Android paywalls in Omi buy through custom actions, not a purchase. */
  platforms: ["ios"],

  presentation: { style: "fullscreen" },
  background: "#050609",
  /** Same as the current control (309317). */
  featureGating: "nonGated",

  /** Full bleed: lib/stage.ts places the content inside the safe area itself. */
  insets: "none",
  scrollEnabled: false,

  /**
   * Omi's two custom store products. Their purchase opens Omi's own Stripe checkout, and the app
   * refuses any other id (SuperwallPurchases in superwall_service.dart).
   */
  products: {
    yearly: "omi_pro_yearly",
    monthly: "omi_pro_monthly",
  },
});
