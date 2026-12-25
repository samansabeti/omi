import * as React from "react";
import { useSuperwallEvent, useSuperwallSnapshot } from "superwall/hooks";

const SCENES = 4;
const FIRST_SCENE_MS = 4600;
const SCENE_MS = 3600;
/** Reduce Motion, and anything that goes wrong, shows this scene, finished and still. */
const STILL = 1;
/** On screen this long without Superwall saying so: show the paywall anyway. */
const OPEN_FALLBACK_MS = 1500;
/** Leaving Omi's checkout makes Superwall report the same paywall as opened again. */
const CHECKOUT_RETURN_MS = 3000;

const reduceMotion = globalThis.matchMedia?.("(prefers-reduced-motion: reduce)");
const onReduceMotion = (changed: () => void) => {
  reduceMotion?.addEventListener("change", changed);
  return () => reduceMotion?.removeEventListener("change", changed);
};

type State = {
  scene: number;
  /** Which presentation this is; the stage is keyed on it, so each one starts from a clean first frame. */
  run: number;
  phase: "wait" | "open" | "still";
  first: boolean;
};

/**
 * The opening and the four scenes. Superwall loads a paywall long before it shows it, so nothing
 * moves until it reports `paywall_open`; each later presentation plays the opening again.
 */
export const useMotion = () => {
  const still = React.useSyncExternalStore(
    onReduceMotion,
    () => reduceMotion?.matches ?? false,
    () => false,
  );
  const { paywall } = useSuperwallSnapshot();
  const [state, setState] = React.useState<State>({ scene: STILL, run: 0, phase: "wait", first: false });
  const timers = React.useRef<{ first?: number; loop?: number }>({});
  const checkout = React.useRef({ open: false, settles: true, until: 0 });

  const stop = React.useCallback(() => {
    window.clearTimeout(timers.current.first);
    window.clearInterval(timers.current.loop);
  }, []);

  const next = () => setState((now) => ({ ...now, scene: (now.scene + 1) % SCENES, first: false }));

  const loop = React.useCallback(() => {
    window.clearInterval(timers.current.loop);
    timers.current.loop = window.setInterval(next, SCENE_MS);
  }, []);

  const open = React.useCallback(() => {
    stop();
    if (still) {
      setState((now) => ({ ...now, scene: STILL, phase: "still", first: false }));
      return;
    }
    setState((now) => ({ scene: 0, run: now.run + 1, phase: "open", first: true }));
    timers.current.first = window.setTimeout(() => {
      next();
      loop();
    }, FIRST_SCENE_MS);
  }, [still, stop, loop]);

  const endCheckout = React.useCallback(() => {
    checkout.current = { open: false, settles: true, until: Date.now() + CHECKOUT_RETURN_MS };
  }, []);

  // `paywall` is a new object for every paywall_open and undefined until the first.
  React.useEffect(() => {
    if (paywall === undefined) return;
    if (checkout.current.open && !checkout.current.settles) return endCheckout();
    if (checkout.current.open || Date.now() < checkout.current.until) return;
    open();
  }, [paywall, open, endCheckout]);

  React.useEffect(() => {
    if (paywall !== undefined) return;
    let visible = 0;
    const timer = window.setInterval(() => {
      visible = document.visibilityState === "visible" ? visible + 250 : 0;
      if (visible < OPEN_FALLBACK_MS) return;
      window.clearInterval(timer);
      setState((now) => ({ ...now, phase: "still" }));
    }, 250);
    return () => window.clearInterval(timer);
  }, [paywall]);

  // Closed for good: hold the first frame again, so the next opening starts from it.
  useSuperwallEvent("paywall_close", () => {
    if (checkout.current.open || Date.now() < checkout.current.until) return;
    stop();
    setState((now) => ({ ...now, scene: STILL, phase: "wait", first: false }));
  });

  React.useEffect(() => stop, [stop]);

  /** Go to a benefit, or to the next one; the loop goes on from there. */
  const show = React.useCallback(
    (scene?: number) => {
      stop();
      setState((now) => ({ ...now, scene: scene ?? (now.scene + 1) % SCENES, first: false }));
      if (!still) loop();
    },
    [still, stop, loop],
  );

  /**
   * Run a purchase without the paywall treating its own checkout as a close and a new opening.
   * `settles`: whether `run` ends with the checkout. Android's doesn't, so there the checkout ends when
   * Superwall reports the paywall open again, or when the reader closes it.
   */
  const duringCheckout = React.useCallback(
    async <T,>(run: () => Promise<T>, settles: boolean): Promise<T> => {
      checkout.current = { open: true, settles, until: 0 };
      try {
        return await run();
      } finally {
        if (settles) endCheckout();
      }
    },
    [endCheckout],
  );

  /** The reader closes the paywall: what follows is a close, not a checkout. */
  const forgetCheckout = React.useCallback(() => {
    if (!checkout.current.settles) checkout.current = { open: false, settles: true, until: 0 };
  }, []);

  return {
    run: state.run,
    className: `s${state.scene} ${state.phase}${state.first ? " first" : ""}`,
    show,
    duringCheckout,
    forgetCheckout,
  };
};
