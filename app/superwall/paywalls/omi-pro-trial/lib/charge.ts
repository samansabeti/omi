/** The day a trial started now is first charged, in the phone's time zone: "Jan 1". */
export const chargeDate = (trialDays: number, now = new Date()) =>
  new Date(now.getFullYear(), now.getMonth(), now.getDate() + trialDays).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
  });
