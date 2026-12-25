import { useEffect, useState } from "react";

import { api } from "../api/client";

type Health = "checking" | "ok" | "down";

const EVERY_MS = 60_000;

export function useHealth(): Health {
  const [health, setHealth] = useState<Health>("checking");
  useEffect(() => {
    let controller = new AbortController();
    const check = () => {
      controller.abort();
      controller = new AbortController();
      const signal = controller.signal;
      api
        .ready(signal)
        .then(() => setHealth("ok"))
        .catch(() => {
          if (!signal.aborted) setHealth("down");
        });
    };
    check();
    const timer = window.setInterval(check, EVERY_MS);
    return () => {
      window.clearInterval(timer);
      controller.abort();
    };
  }, []);
  return health;
}

const LABEL: Record<Health, string> = {
  checking: "Checking course-service…",
  ok: "course-service healthy",
  down: "course-service not answering",
};

export function HealthLine() {
  const health = useHealth();
  return (
    <div className="health" role="status" aria-live="polite">
      <span className={`dot dot-${health}`} aria-hidden="true" />
      <span className="health-label">{LABEL[health]}</span>
    </div>
  );
}
