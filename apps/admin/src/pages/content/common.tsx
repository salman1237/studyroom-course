import type { ReactNode } from "react";

import type { Loaded } from "../../api/useApi";

export type LoadedApi<T> = { result: Loaded<T>; reload: () => void };

export type Tone = "ok" | "warn" | "bad" | "muted" | "indigo";

export function Badge({ tone, children }: { tone: Tone; children: ReactNode }) {
  return <span className={`badge badge-${tone}`}>{children}</span>;
}

/** The loading line, or the error with Try again, around a loaded view; the last data stays on screen. */
export function LoadView<T>({
  loaded,
  what,
  children,
}: {
  loaded: LoadedApi<T>;
  what: string;
  children: (data: T) => ReactNode;
}) {
  const { result, reload } = loaded;
  return (
    <>
      {result.status === "error" ? (
        <div className="callout-light" role="alert">
          <span>{result.message}</span>
          <button type="button" className="btn btn-light" onClick={reload}>
            Try again
          </button>
        </div>
      ) : null}
      {result.data !== null ? (
        <div className={result.status === "loading" ? "refreshing-block" : undefined}>
          {children(result.data)}
        </div>
      ) : result.status === "loading" ? (
        <p className="muted" role="status">
          Loading {what}…
        </p>
      ) : null}
    </>
  );
}
