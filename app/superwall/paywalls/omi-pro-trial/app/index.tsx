import * as React from "react";
import { useActions, useHaptics, useTranslation, useVariables } from "superwall/hooks";
import { Demo } from "../components/Demo";
import { Fit } from "../components/Fit";
import { Ring } from "../components/Ring";
import { useBuy } from "../lib/buy";
import { chargeDate } from "../lib/charge";
import { useMotion } from "../lib/motion";
import { useOffer } from "../lib/offer";
import { BILLED_LINE } from "../lib/options";
import { useStage } from "../lib/stage";

const TERMS_URL = "https://www.omi.me/pages/terms-of-service";
const PRIVACY_URL = "https://www.omi.me/pages/privacy";

const BENEFITS = ["transcription", "voices", "summary", "ask"] as const;

/** Omi reminds three days before the trial ends (backend/utils/trial_reminder.py). */
const REMIND_DAYS_BEFORE = 3;

const MOMENTS = [
  { id: "access", day: () => 0 },
  { id: "remind", day: (trial: number) => trial - REMIND_DAYS_BEFORE },
  { id: "billing", day: (trial: number) => trial },
] as const;

/** The billed line, with the amount in bold when the large version is on. */
const billed = (line: string, amount: string, large: boolean) => {
  const at = line.indexOf(amount);
  if (!large || at < 0) return line;
  return (
    <>
      {line.slice(0, at)}
      <b>{amount}</b>
      {line.slice(at + amount.length)}
    </>
  );
};

/** Its place in the opening's wave, in ms. */
const enter = (delay: number) => ({ "--d": delay }) as React.CSSProperties;

export default function Index() {
  const { t } = useTranslation();
  const { close, restore, openUrl } = useActions();
  const { buy: checkout, android } = useBuy();
  const { params } = useVariables();
  const haptics = useHaptics();
  const offer = useOffer();
  const motion = useMotion();
  const stage = useStage(android);
  const [picked, setPicked] = React.useState<"yearly" | "monthly">("yearly");
  const large = BILLED_LINE[android ? "android" : "ios"] === "large";
  const lastBuy = React.useRef(0);

  // Every presentation starts on Yearly.
  React.useEffect(() => setPicked("yearly"), [motion.run]);

  // Yearly unless the reader says otherwise, or the catalog sells only monthly.
  const plan = offer.yearly || !offer.monthly ? picked : "monthly";
  const both = offer.yearly !== undefined && offer.monthly !== undefined;
  const { days } = offer;
  // Read on every render, and every opening renders again, so a paywall loaded yesterday is right today.
  const date = chargeDate(days);

  const pick = (next: "yearly" | "monthly") => {
    if (next !== plan) haptics.selection();
    setPicked(next);
  };

  const buy = () => {
    // One checkout per tap. The app draws its own spinner over the paywall and reports failures.
    if (Date.now() - lastBuy.current < 1000) return;
    lastBuy.current = Date.now();
    haptics.medium();
    void (android ? checkout(plan) : motion.duringCheckout(() => checkout(plan)));
  };

  const link = (run: () => void) => () => {
    haptics.light();
    run();
  };

  return (
    <main
      className={`npw ${motion.className} ${plan === "yearly" ? "yr" : "mo"}${stage.compact ? " compact" : ""}`}
    >
      <div
        ref={stage.probe}
        style={{
          position: "absolute",
          width: "var(--sw-safe-area-inset-bottom)",
          height: "var(--sw-safe-area-inset-top)",
        }}
      />
      <div key={motion.run} className="stage" style={stage.style}>
        <div className="ab hero">
          <div className="ab glow" />
        </div>
        <div className="ab sheet" />

        <div className="ab brand">
          <div ref={stage.mark} className="mark" aria-hidden="true">
            <Ring />
          </div>
          <span className="in" style={enter(480)}>
            {t("brand")}
          </span>
        </div>

        {/* The app hides the close control for a hard paywall; it only does so at sign-up. */}
        {params.omi_hard === true ? null : (
          <button type="button" className="ab x in" style={enter(0)} aria-label={t("close")} onClick={link(() => void close())}>
            <span>
              <svg width="14" height="14" viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
                <path d="M2 2 12 12M12 2 2 12" />
              </svg>
            </span>
          </button>
        )}

        <h1 className="ab head">
          {/* Short phones have no brand row, so the headline carries the name. */}
          {stage.compact ? <small className="up" style={enter(330)}>{t("brand")}</small> : null}
          <span className="up" style={enter(330)}>
            {t("headline.try")} <em>{t("headline.free")}</em>
          </span>{" "}
          <span className="up" style={enter(390)}>
            {t("headline.days", { days })}
          </span>
        </h1>

        <Demo />

        <div className="ab caption up" style={enter(400)}>
          {BENEFITS.map((id, k) => (
            <div key={id} className={`lay c${k}`}>
              <strong>{t(`benefits.${id}.title`)}</strong>
              <em>{t(`benefits.${id}.body`)}</em>
            </div>
          ))}
        </div>
        <button
          type="button"
          className="ab advance"
          aria-hidden="true"
          tabIndex={-1}
          onClick={() => {
            haptics.selection();
            motion.show();
          }}
        />
        <div className="ab pages in" style={enter(460)}>
          {BENEFITS.map((id, k) => (
            <button
              key={id}
              type="button"
              className={`g${k}`}
              aria-label={t(`benefits.${id}.title`)}
              onClick={() => {
                haptics.selection();
                motion.show(k);
              }}
            />
          ))}
        </div>

        <div className="ab trial">
          <div className="ab rail" />
          {MOMENTS.map(({ id, day }, i) => (
            <React.Fragment key={id}>
              <span className={`ab dot p${i}`} style={enter(520 + i * 220)} />
              <div className={`ab label in p${i}`} style={enter(560 + i * 220)}>
                <b>{i === 0 ? t("trial.today") : t("trial.in", { days: day(days) })}</b>
                <span>{t(`trial.${id}`)}</span>
              </div>
            </React.Fragment>
          ))}
        </div>

        {both ? (
          <div className="ab pill up" style={enter(410)}>
            <div role="radiogroup" aria-label={t("plan.label")}>
              <div className="ab thumb" />
              <button
                type="button"
                role="radio"
                aria-checked={plan === "monthly"}
                className="pb pm"
                onClick={() => pick("monthly")}
              >
                {t("plan.monthly")}
              </button>
              <button
                type="button"
                role="radio"
                aria-checked={plan === "yearly"}
                className="pb py"
                onClick={() => pick("yearly")}
              >
                {t("plan.yearly")}
                {offer.saving ? <span className="off">{t("plan.save", { percent: offer.saving })}</span> : null}
              </button>
            </div>
          </div>
        ) : null}

        <div className={`ab price up${large ? " billed-large" : ""}`} style={enter(460)}>
          <div className="big">
            <Fit>{offer.zero ? t("price.today", { zero: offer.zero }) : t("price.nothing")}</Fit>
          </div>
          {offer.yearly ? (
            <div className="sw oy" aria-hidden={plan !== "yearly"}>
              <p>
                <Fit>
                  {t("price.then")} {offer.yearlyPerMonth && offer.monthly ? <s>{offer.monthly}</s> : null}{" "}
                  <b>{offer.yearlyPerMonth ?? offer.yearly}</b>
                  {t(offer.yearlyPerMonth ? "plan.perMonth" : "plan.perYear")}
                </Fit>
              </p>
              <p className="billed">
                <Fit>
                  {billed(
                    android
                      ? t("price.chargeYearly", { price: offer.yearly, date })
                      : t("price.yearly", { price: offer.yearly }),
                    offer.yearly,
                    large,
                  )}
                </Fit>
              </p>
            </div>
          ) : null}
          {offer.monthly ? (
            <div className="sw om" aria-hidden={plan !== "monthly"}>
              <p>
                <Fit>
                  {t("price.then")} <b>{offer.monthly}</b>
                  {t("plan.perMonth")}
                </Fit>
              </p>
              <p className="billed">
                <Fit>
                  {android
                    ? billed(t("price.chargeMonthly", { price: offer.monthly, date }), offer.monthly, large)
                    : t("price.monthly")}
                </Fit>
              </p>
            </div>
          ) : null}
        </div>

        <div className="ab buy up" style={enter(510)}>
          <button type="button" className="cta" onClick={buy}>
            {t("cta", { days })}
          </button>
        </div>

        <p className="ab renews up" style={enter(540)}>
          {t("renews")}
        </p>

        <div className="ab legal up" style={enter(560)}>
          <button type="button" onClick={link(() => void openUrl(TERMS_URL))}>
            {t("legal.terms")}
          </button>
          <button type="button" onClick={link(() => void openUrl(PRIVACY_URL))}>
            {t("legal.privacy")}
          </button>
          <button type="button" onClick={link(() => void restore())}>
            {t("legal.restore")}
          </button>
        </div>
      </div>
    </main>
  );
}
