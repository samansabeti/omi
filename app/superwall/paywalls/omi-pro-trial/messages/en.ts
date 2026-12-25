export default {
  brand: "Omi Pro",
  close: "Close",
  headline: { try: "Try", free: "free", days: "for {days} days" },
  benefits: {
    transcription: { title: "Unlimited transcription", body: "Every conversation from start to finish" },
    voices: { title: "A name on every voice", body: "Tag someone once and Omi remembers" },
    summary: { title: "A summary of every conversation", body: "Clean notes and next steps kept forever" },
    ask: { title: "Ask Omi anything", body: "Answers from everything you record" },
  },
  trial: {
    today: "Today",
    in: "In {days} days",
    access: "Full access",
    remind: "We remind you",
    billing: "Billing starts",
  },
  plan: { label: "Billing period", monthly: "Monthly", yearly: "Yearly", perMonth: "/month", perYear: "/year", save: "Save {percent}%" },
  cta: "Start {days}-Day Free Trial",
  price: {
    today: "{zero} due today",
    nothing: "Nothing due today",
    then: "then",
    yearly: "Billed yearly at {price}. Cancel anytime.",
    monthly: "Billed monthly. Cancel anytime.",
    /** Android: the first charge and its date. */
    chargeYearly: "{price} on {date}, then yearly. Cancel anytime.",
    chargeMonthly: "{price} on {date}, then monthly. Cancel anytime.",
  },
  renews: "Renews automatically until cancelled in Settings.",
  legal: { terms: "Terms", privacy: "Privacy", restore: "Restore" },
} as const;
