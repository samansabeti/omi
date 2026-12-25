/**
 * The size of the line above the button: "Billed yearly at US$269.91" on iOS, "US$269.91 on Jan 1, then
 * yearly" on Android. "small" is the approved iOS design. "large" sets it at the size of the per-month
 * figure, with the amount in black. Nothing else moves.
 */
export const BILLED_LINE: Record<"ios" | "android", "small" | "large"> = {
  ios: "small",
  android: "large",
};
