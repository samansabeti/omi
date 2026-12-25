import { useVariables } from "superwall/hooks";

export type Offer = {
  days: number;
  yearly?: string;
  yearlyPerMonth?: string;
  monthly?: string;
  saving?: number;
  /** Zero, written the way the catalog writes its prices: "US$22.49" gives "US$0". */
  zero?: string;
};

const text = (value: unknown) => (typeof value === "string" && value !== "" ? value : undefined);
const number = (value: unknown) => {
  const parsed = Number(value);
  return value !== null && value !== "" && Number.isFinite(parsed) && parsed > 0 ? parsed : undefined;
};

/**
 * What the paywall sells, in the words of Omi's catalog. The app sends these with every placement
 * and also as user attributes (SuperwallSession.priceAttributes); the placement's copy is newer.
 * No price is typed anywhere in this paywall.
 */
export const useOffer = (): Offer => {
  const { params, user } = useVariables();
  const read = (key: string): unknown => params[key] ?? user[key];
  const yearly = text(read("omi_yearly_price"));
  const monthly = text(read("omi_monthly_price"));
  return {
    days: number(read("omi_trial_days")) ?? 7,
    yearly,
    yearlyPerMonth: text(read("omi_yearly_per_month")),
    monthly,
    saving: number(read("omi_yearly_saving_percent")),
    zero: (yearly ?? monthly)?.replace(/\d(?:[\d.,\s]*\d)?/, "0"),
  };
};
