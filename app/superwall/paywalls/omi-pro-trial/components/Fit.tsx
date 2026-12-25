import * as React from "react";

/**
 * One line that never wraps or leaves the screen. Omi's prices come in local currencies, and some are
 * long ("IDR 4,399,000.00"). A line that fits, like every US price, is left exactly as designed.
 */
export const Fit = ({ children }: React.PropsWithChildren) => {
  const line = React.useRef<HTMLSpanElement>(null);

  React.useLayoutEffect(() => {
    const span = line.current;
    const room = span?.parentElement?.clientWidth;
    if (!span || !room) return;
    span.style.transform = "";
    const scale = room / span.offsetWidth;
    if (scale < 1) span.style.transform = `scale(${scale})`;
  });

  return (
    <span ref={line} className="fit">
      {children}
    </span>
  );
};
