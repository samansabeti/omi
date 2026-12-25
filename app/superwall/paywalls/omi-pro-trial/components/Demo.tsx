import type { CSSProperties } from "react";
import { Ring } from "./Ring";

const PEOPLE = [
  { name: "Maya", from: 0 },
  { name: "Leo", from: 6 },
];
const SAID = ["Let’s ship the beta on Friday.", "I’ll have the fixes in by Thursday."];
const TASKS = ["Ship the beta Friday", "Fixes in by Thursday"];

const Words = ({ text, from = 0 }: { text: string; from?: number }) =>
  text.split(" ").map((word, i) => (
    <span key={word} className="w" style={{ "--n": from + i } as CSSProperties}>
      {word}
      {"\u00a0"}
    </span>
  ));

/** One conversation told four ways: transcribed, named, summarised, answered. Decorative. */
export const Demo = () => (
  <div className="ab demo up" aria-hidden="true" style={{ "--d": 350 } as CSSProperties}>
    <div className="lay talk">
      {PEOPLE.map((who, i) => (
        <div key={who.name} className={`said l${i + 1}`}>
          <div className="nm">
            <span>Speaker {i + 1}</span>
            <span>{who.name}</span>
          </div>
          <p>
            <Words text={SAID[i] ?? ""} from={who.from} />
          </p>
        </div>
      ))}
    </div>
    <div className="lay sum">
      {TASKS.map((task, i) => (
        <div key={task} className={`task l${i + 1}`}>
          {task}
          <svg width="20" height="20" viewBox="0 0 20 20" fill="none">
            <path
              className="ck"
              d="M4 10.6 8.2 14.6 16 6"
              stroke="#ffffff"
              strokeWidth="2.2"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </svg>
        </div>
      ))}
    </div>
    <div className="lay ask">
      <div className="question">When do we ship?</div>
      <div className="an">
        <span>
          <Ring />
        </span>
        <Words text="Friday. Fixes land Thursday." />
      </div>
    </div>
    {PEOPLE.map((who, i) => (
      <div key={who.name} className={`who w${i + 1}`}>
        <em>{i + 1}</em>
        <b>{who.name[0]}</b>
      </div>
    ))}
  </div>
);
