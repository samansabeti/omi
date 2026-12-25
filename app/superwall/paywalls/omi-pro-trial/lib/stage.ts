import * as React from "react";

/** The design: 402 x 874, its content between y = 62 (under the status bar) and y = 834. */
const WIDTH = 402;
const TOP = 62;
const CONTENT = 772;
/** Short phones drop the brand row and the second line of each benefit. */
const COMPACT_SAVES = 78;
const MAX_SCALE = 1.3;
/** Keeps clear of Android's status bar and three-button bar if the app reports no insets. */
const ANDROID_TOP = 40;
const ANDROID_BOTTOM = 48;

export type Stage = { compact: boolean; style: React.CSSProperties };

const fit = (width: number, height: number, inset: number, bottom: number): Stage => {
  const room = height - inset - (bottom > 0 ? bottom + 6 : 16);
  const wide = Math.min(width / WIDTH, MAX_SCALE);
  const compact = room / CONTENT < wide * 0.93;
  const content = compact ? CONTENT - COMPACT_SAVES : CONTENT;
  const scale = Math.min(wide, room / content);
  const left = (width - WIDTH * scale) / 2;
  // Phones pin the content under the status bar; a much taller screen (iPad) centres it.
  const spare = room - content * scale;
  const top = inset - TOP * scale + (spare > 60 ? spare / 2 : 0);
  return {
    compact,
    style: {
      transform: `translate(${left}px, ${top}px) scale(${scale})`,
      "--ex": `${Math.ceil(left / scale) + 1}px`,
      "--ey": `${Math.max(0, Math.ceil(top / scale) + 1)}px`,
    } as React.CSSProperties,
  };
};

/** Fits the stage to the screen it is on. Put `probe` on an empty element: it measures the top and bottom insets. */
export const useStage = (android: boolean) => {
  const probe = React.useRef<HTMLDivElement>(null);
  const mark = React.useRef<HTMLDivElement>(null);
  const [stage, setStage] = React.useState<Stage>(() => fit(WIDTH, 874, TOP, 34));

  const [center, setCenter] = React.useState(48);

  React.useLayoutEffect(() => {
    const measure = () => {
      const insets = probe.current?.getBoundingClientRect();
      // The mark's place depends on the width of "Omi Pro" in the phone's own font.
      if (mark.current) setCenter(WIDTH / 2 - mark.current.offsetLeft - mark.current.offsetWidth / 2);
      if (window.innerWidth > 0 && window.innerHeight > 0)
        setStage(
          fit(
            window.innerWidth,
            window.innerHeight,
            Math.max(insets?.height ?? 0, android ? ANDROID_TOP : 16),
            Math.max(insets?.width ?? 0, android ? ANDROID_BOTTOM : 0),
          ),
        );
    };
    measure();
    const observer = new ResizeObserver(measure);
    if (probe.current) observer.observe(probe.current);
    window.addEventListener("resize", measure);
    return () => {
      observer.disconnect();
      window.removeEventListener("resize", measure);
    };
  }, [android]);

  return { probe, mark, compact: stage.compact, style: { ...stage.style, "--mx": `${center}px` } as React.CSSProperties };
};
