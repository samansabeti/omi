import * as React from "react";
import { useActions, useDevice, usePurchase } from "superwall/hooks";

export type Plan = "yearly" | "monthly";

/**
 * Opens Omi's own Stripe checkout for a plan.
 * - iOS: a Superwall purchase of a custom store product. It settles when the checkout closes.
 * - Android: a custom action. Superwall hears nothing back, so it settles at once.
 */
export const useBuy = () => {
  const { purchase } = usePurchase();
  const { customAction } = useActions();
  const { hostPlatform } = useDevice();
  const android = hostPlatform === "android";
  const buy = React.useCallback(
    async (plan: Plan): Promise<unknown> => (android ? customAction(`omi_buy_${plan}`) : purchase(plan)),
    [android, customAction, purchase],
  );
  return { buy, android };
};
