import { useEffect, useId, useState } from "react";

import type { AttemptDay } from "../../api/client";
import { formatDay, formatNumber } from "../../lib/format";

export type Kind = "all" | "mock" | "practice" | "drill" | "ranked";

export const KINDS: readonly { id: Kind; label: string }[] = [
  { id: "all", label: "All" },
  { id: "mock", label: "Mocks" },
  { id: "practice", label: "Practice" },
  { id: "drill", label: "Drills" },
  { id: "ranked", label: "Ranked" },
];

const MODES = ["mock", "practice", "drill", "ranked"] as const;
const MODE_LABEL: Record<(typeof MODES)[number], string> = {
  mock: "mock",
  practice: "practice",
  drill: "drill",
  ranked: "ranked",
};
const MODE_HEADING: Record<(typeof MODES)[number], string> = {
  mock: "Mocks",
  practice: "Practice",
  drill: "Drills",
  ranked: "Ranked",
};

export function countFor(day: AttemptDay, kind: Kind): number {
  return kind === "all" ? day.mock + day.practice + day.drill + day.ranked : day[kind];
}

/** Clean y-axis ticks from 0: a step of 1, 2 or 5 × 10^n giving at most 4 intervals. */
export function ticksFor(max: number): number[] {
  if (max <= 0) return [0, 1];
  let step = 1;
  for (let scale = 1; ; scale *= 10) {
    const found = [1, 2, 5].map((m) => m * scale).find((s) => s * 4 >= max);
    if (found !== undefined) {
      step = found;
      break;
    }
  }
  const top = Math.ceil(max / step) * step;
  return Array.from({ length: top / step + 1 }, (_, i) => i * step);
}

function breakdown(day: AttemptDay): string {
  return MODES.map((mode) => `${formatNumber(day[mode])} ${MODE_LABEL[mode]}`).join(", ");
}

/** Attempts handed in per day, one column per day (a single series: the kind picked above it). Each column is
 * focusable and shows its numbers on hover or focus; the same numbers are in the table view. */
export function AttemptsChart({
  days,
  kind,
  showTable,
}: {
  days: AttemptDay[];
  kind: Kind;
  showTable: boolean;
}) {
  const [active, setActive] = useState<number | null>(null);
  const tipId = useId();
  useEffect(() => {
    if (active === null) return;
    // Escape dismisses the tooltip however it opened, hover or focus, without moving focus (WCAG 1.4.13).
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") setActive(null);
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [active]);
  const counts = days.map((day) => countFor(day, kind));
  const ticks = ticksFor(Math.max(0, ...counts));
  const top = ticks[ticks.length - 1] ?? 1;
  const total = counts.reduce((a, b) => a + b, 0);
  const kindLabel =
    kind === "all" ? "attempts" : (KINDS.find((k) => k.id === kind)?.label.toLowerCase() ?? "attempts");
  const last = days.length - 1;

  if (showTable) {
    return (
      <table className="data-table">
        <caption className="sr-only">Attempts handed in per day</caption>
        <thead>
          <tr>
            <th scope="col">Day</th>
            {MODES.map((mode) => (
              <th scope="col" key={mode} className="num">
                {MODE_HEADING[mode]}
              </th>
            ))}
            <th scope="col" className="num">
              All
            </th>
          </tr>
        </thead>
        <tbody>
          {days.map((day) => (
            <tr key={day.date}>
              <th scope="row">{formatDay(day.date)}</th>
              {MODES.map((mode) => (
                <td key={mode} className="num">
                  {formatNumber(day[mode])}
                </td>
              ))}
              <td className="num">{formatNumber(countFor(day, "all"))}</td>
            </tr>
          ))}
        </tbody>
      </table>
    );
  }

  return (
    <div className="chart">
      {total === 0 ? <p className="chart-empty">No {kindLabel} handed in these 14 days.</p> : null}
      <div className="chart-plot">
        <div className="chart-axis" aria-hidden="true">
          {ticks.map((t) => (
            <span key={t} style={{ bottom: `${(t / top) * 100}%` }}>
              {formatNumber(t)}
            </span>
          ))}
        </div>
        <div className="chart-area">
          {ticks.map((t) => (
            <div
              key={t}
              className="chart-grid"
              style={{ bottom: `${(t / top) * 100}%` }}
              aria-hidden="true"
            />
          ))}
          <div className="chart-columns" role="list" aria-label={`${kindLabel} per day`}>
            {days.map((day, i) => {
              const n = counts[i] ?? 0;
              const isActive = active === i;
              return (
                <div className="chart-slot" key={day.date} role="listitem">
                  {i === last && n > 0 ? <span className="chart-label">{formatNumber(n)}</span> : null}
                  <button
                    type="button"
                    className={`chart-col${isActive ? " active" : ""}`}
                    aria-label={`${formatDay(day.date)}: ${formatNumber(n)} (${breakdown(day)})`}
                    aria-describedby={isActive ? tipId : undefined}
                    onPointerEnter={() => setActive(i)}
                    onPointerLeave={() => setActive((v) => (v === i ? null : v))}
                    onFocus={() => setActive(i)}
                    onBlur={() => setActive((v) => (v === i ? null : v))}
                    onKeyDown={(event) => {
                      if (event.key === "Escape") setActive(null); // dismiss without moving focus (WCAG 1.4.13)
                    }}
                  >
                    <span className="chart-bar" style={{ height: `${(n / top) * 100}%` }} />
                  </button>
                  {isActive ? (
                    <div className="chart-tip" id={tipId} role="tooltip">
                      <strong>{formatNumber(n)}</strong>
                      <span>{formatDay(day.date)}</span>
                      <span className="chart-tip-rows">{breakdown(day)}</span>
                    </div>
                  ) : null}
                </div>
              );
            })}
          </div>
        </div>
      </div>
      <div className="chart-x" aria-hidden="true">
        <span>{days[0] ? formatDay(days[0].date) : ""}</span>
        <span>{days[last] ? formatDay(days[last].date) : ""}</span>
      </div>
    </div>
  );
}
