/**
 * How "Billed yearly at US$269.91" reads. "small" is the approved design. "large" sets the line at the
 * size of the monthly figure, with the amount in black, for App Review 3.1.2. Nothing else moves.
 */
export const BILLED_LINE: Record<"ios" | "android", "small" | "large"> = {
  ios: "small",
  android: "small",
};
