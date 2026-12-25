import type { CSSProperties } from "react";

/** Omi's mark: eight dots, drawn at four times the header's size (theme.css scales it down). */
export const Ring = () => (
  <div className="ring">
    <div className="unwind">
      {Array.from({ length: 8 }, (_, k) => (
        <i key={k} style={{ "--a": `${k * 45}deg` } as CSSProperties} />
      ))}
    </div>
  </div>
);
