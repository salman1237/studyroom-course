import { useEffect, useId, useRef, useState } from "react";
import { Link, useNavigate, useParams, useSearchParams } from "react-router";

import {
  ApiError,
  api,
  type ImportRunItem,
  type ImportRunPage,
  type ImportSetResult,
} from "../../api/client";
import { useAuth } from "../../auth/AuthContext";
import { useAdminApi } from "../../api/useApi";
import { formatDateTime, formatNumber } from "../../lib/format";
import { Badge, type LoadedApi, LoadView, type Tone } from "./common";

export const PER_PAGE = 20;

const MODE_NAME: Record<string, string> = { all: "Daily sync", demo: "Demo papers", sets: "Chosen papers" };

/** How often a run's page asks again while the run is going (F088). */
export const POLL_MS = 4000;

/** "Import now" for a run started from the console (F088), else what kind of run it was. */
function runName(run: ImportRunItem): string {
  return run.started_from_console ? "Import now" : (MODE_NAME[run.mode] ?? run.mode);
}

/** An unfinished run is going only while an import holds the server's lock (`importRunning`): the import that takes
 * it closes every run a dead process left unfinished first, so then the unfinished one is the live one. */
function going(run: ImportRunItem, importRunning: boolean): boolean {
  return run.finished_at === null && importRunning;
}

function runState(run: ImportRunItem, importRunning: boolean) {
  if (run.finished_at === null) {
    return importRunning ? <Badge tone="indigo">Running</Badge> : <Badge tone="warn">Didn't finish</Badge>;
  }
  if (run.aborted === "Interrupted") return <Badge tone="warn">Interrupted</Badge>;
  if (run.aborted) return <Badge tone="bad">Stopped early</Badge>;
  if (run.withdrawal_refused) return <Badge tone="warn">Check</Badge>;
  return <Badge tone="ok">Finished</Badge>;
}

const OUTCOME: Record<string, [string, Tone]> = {
  imported: ["Imported", "ok"],
  new_release: ["New release", "ok"],
  made_current: ["Made current", "ok"],
  unchanged: ["Unchanged", "muted"],
  checked: ["Checked", "muted"],
};

export function outcome(set: ImportSetResult): [string, Tone] {
  if (set.outcome === "failed" || set.error !== null) {
    return set.error_kind === "content" ? ["Refused", "warn"] : ["Failed", "bad"];
  }
  return OUTCOME[set.outcome] ?? [set.outcome, "muted"];
}

function why(set: ImportSetResult): string {
  if (set.error !== null) {
    // the importer's ERROR / WHY / FIX lines, kept as lines (.why is pre-line)
    return set.error_kind === null || set.error_kind === "content"
      ? set.error
      : `${set.error}\nKind: ${set.error_kind}. The next sync tries it again.`;
  }
  if (set.outcome === "unchanged") return "Same release as last sync";
  const counts = `${formatNumber(set.questions)} questions, ${formatNumber(set.held)} held, ${formatNumber(set.bonus)} bonus`;
  return set.release ? `Release ${set.release}: ${counts}` : counts;
}

/** The page of the runs list in the address (?page=2), so a run's "← All import runs" goes back to it. */
function pageFrom(params: URLSearchParams): number {
  const n = Number(params.get("page"));
  return Number.isInteger(n) && n >= 1 ? n : 1;
}

function RunsTable({ page }: { page: ImportRunPage }) {
  if (page.items.length === 0) return <p className="muted">No import runs on this page.</p>;
  // The run going now is the newest one (it was stored after the dead ones were closed): the top of page 1.
  const newest = page.page === 1 ? page.items[0] : undefined;
  const liveId = page.import_running && newest?.finished_at === null ? newest.id : null;
  return (
    <div className="table-scroll">
      <table className="data-table roomy">
        <thead>
          <tr>
            <th scope="col">Started (Dhaka)</th>
            <th scope="col">Run</th>
            <th scope="col" className="num">
              Imported
            </th>
            <th scope="col" className="num">
              Refused
            </th>
            <th scope="col" className="num">
              Failed
            </th>
            <th scope="col" className="num">
              Withdrawn
            </th>
            <th scope="col">State</th>
          </tr>
        </thead>
        <tbody>
          {page.items.map((run) => (
            <tr key={run.id}>
              <td>
                <Link
                  className="row-link"
                  to={`/content/imports/${run.id}${page.page > 1 ? `?page=${page.page}` : ""}`}
                >
                  {formatDateTime(run.started_at)}
                </Link>
              </td>
              <td>
                {runName(run)}
                {run.started_from_console && run.started_by_username ? (
                  <span className="sub">by {run.started_by_username}</span>
                ) : null}
              </td>
              <td className="num">{formatNumber(run.sets_ok)}</td>
              <td className="num">{run.sets_refused === null ? "–" : formatNumber(run.sets_refused)}</td>
              <td className="num">
                {run.sets_errored === null ? formatNumber(run.sets_failed) : formatNumber(run.sets_errored)}
              </td>
              <td className="num">{formatNumber(run.withdrawn)}</td>
              <td>{runState(run, run.id === liveId)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function OtherPage({ page, round }: { page: number; round: number }) {
  const loaded = useAdminApi(api.importRuns(page, PER_PAGE), round);
  return (
    <LoadView loaded={loaded} what="the import runs">
      {(data) => <RunsTable page={data} />}
    </LoadView>
  );
}

/** Start an import of every published set now (F088). Off while the server says an import holds its lock (a run
 * left unfinished by a restart doesn't count); the server still refuses a second one with 409. */
function ImportNowButton({
  running,
  onStarted,
}: {
  running: boolean;
  onStarted: (run: ImportRunItem) => void;
}) {
  const { state, expire } = useAuth();
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const noteId = useId();
  const start = async () => {
    if (state.status !== "signedIn") return;
    setBusy(true);
    setProblem(null);
    try {
      onStarted(await api.importNow(state.token));
    } catch (error) {
      if (error instanceof ApiError && (error.status === 401 || error.status === 403)) {
        expire(error.status === 403 ? "notAdmin" : "expired");
        return;
      }
      setProblem(
        error instanceof ApiError && error.code === "import_running"
          ? "An import is already running (the daily sync or another Import now). Wait for it to finish: it is at the top of the list."
          : error instanceof ApiError
            ? error.message
            : "Something went wrong. Try again.",
      );
    } finally {
      setBusy(false);
    }
  };
  return (
    <div className="import-now">
      <button
        type="button"
        className="btn btn-primary"
        disabled={busy || running}
        aria-describedby={noteId}
        onClick={() => void start()}
      >
        {busy ? "Starting…" : "Import now"}
      </button>
      <span className="muted" id={noteId}>
        {running
          ? "An import is running."
          : "Imports every published paper from the question bank now, like the daily sync."}
      </span>
      {problem ? (
        <p className="callout-light" role="alert">
          {problem}
        </p>
      ) : null}
    </div>
  );
}

export function ImportRuns({ first, round }: { first: LoadedApi<ImportRunPage>; round: number }) {
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const page = pageFrom(params);
  const setPage = (n: number) => setParams(n > 1 ? { page: String(n) } : {});
  const total = first.result.data?.total ?? 0;
  const pages = Math.max(1, Math.ceil(total / PER_PAGE));
  return (
    <section className="card stack-14" aria-labelledby="runs-title">
      <div className="card-head">
        <div className="stack-6">
          <h2 id="runs-title">Import runs</h2>
          <span className="muted">
            Newest first. When a set doesn't import, nothing from that attempt is stored (an earlier release
            stays as it was): fix it at the question bank and the next sync picks it up.
          </span>
        </div>
        <ImportNowButton
          running={first.result.data?.import_running === true}
          onStarted={(run) => {
            first.reload();
            void navigate(`/content/imports/${run.id}`);
          }}
        />
      </div>
      {page === 1 ? (
        <LoadView loaded={first} what="the import runs">
          {(data) =>
            data.total === 0 ? <p className="muted">No import has run yet.</p> : <RunsTable page={data} />
          }
        </LoadView>
      ) : (
        <OtherPage key={page} page={page} round={round} />
      )}
      {pages > 1 ? (
        <div className="pager" role="group" aria-label="Pages">
          <button
            type="button"
            className="btn btn-light small"
            disabled={page <= 1}
            onClick={() => setPage(page - 1)}
          >
            Newer
          </button>
          <span className="muted">
            Page {formatNumber(page)} of {formatNumber(pages)}
          </span>
          <button
            type="button"
            className="btn btn-light small"
            disabled={page >= pages}
            onClick={() => setPage(page + 1)}
          >
            Older
          </button>
        </div>
      ) : null}
    </section>
  );
}

function Run({ runId, round, onFinished }: { runId: string; round: number; onFinished: () => void }) {
  const [tick, setTick] = useState(0);
  const loaded = useAdminApi(api.importRun(runId), round + tick);
  const [all, setAll] = useState(false);
  const run = loaded.result.data?.run;
  const live = run !== undefined && going(run, loaded.result.data?.import_running === true);
  // While the run goes, ask again every few seconds; when it finishes, the lists above are reloaded once.
  useEffect(() => {
    if (!live || loaded.result.status === "loading") return;
    const timer = window.setTimeout(() => setTick((n) => n + 1), POLL_MS);
    return () => window.clearTimeout(timer);
  }, [live, loaded.result]);
  const wasLive = useRef(false);
  useEffect(() => {
    if (live) wasLive.current = true;
    else if (wasLive.current && run !== undefined) {
      wasLive.current = false;
      onFinished();
    }
  }, [live, run, onFinished]);
  return (
    <LoadView loaded={loaded} what="the run">
      {({ run, sets, withdrawn, error, import_running }) => {
        const notImported = sets.filter((s) => s.error !== null || s.outcome === "failed");
        const shown = all || notImported.length === 0 ? sets : notImported;
        return (
          <section className="card stack-14" aria-labelledby="run-title">
            <div className="card-head">
              <div className="stack-6">
                <h2 id="run-title">
                  {runName(run)}, {formatDateTime(run.started_at)}
                </h2>
                {run.started_from_console ? (
                  <span className="muted">
                    Started from the console by {run.started_by_username ?? "a console admin"}
                  </span>
                ) : null}
                <span className="muted">
                  {formatNumber(run.sets_ok)} imported · {formatNumber(run.sets_failed)} not imported
                  {run.sets_refused !== null && run.sets_failed > 0
                    ? ` (${formatNumber(run.sets_refused)} refused by the checks, ${formatNumber(run.sets_errored ?? 0)} failed)`
                    : ""}
                  {run.finished_at
                    ? ` · finished ${formatDateTime(run.finished_at)}`
                    : " · no finish recorded"}
                </span>
              </div>
              {runState(run, import_running)}
            </div>
            {going(run, import_running) ? (
              <div className="import-progress" role="status">
                {run.planned === null || run.planned === undefined ? (
                  <span>Reading the question bank's catalogue…</span>
                ) : (
                  <>
                    <span>
                      {formatNumber(run.sets_ok + run.sets_failed)} of {formatNumber(run.planned)} sets done
                    </span>
                    <progress
                      max={Math.max(run.planned, 1)}
                      value={Math.min(run.sets_ok + run.sets_failed, run.planned)}
                      aria-label="Sets done"
                    />
                  </>
                )}
                <span className="muted">This page updates by itself until the run finishes.</span>
              </div>
            ) : null}
            {run.finished_at === null && !import_running ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Didn't finish</span>
                Nothing is importing now, so this run stopped without finishing (course-service restarted
                during it). The next import marks it Interrupted and tries every set again.
              </p>
            ) : run.aborted === "Interrupted" ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Interrupted</span>
                course-service stopped during this run (a restart or a deploy), so it never finished. The sets
                below were stored; the next import tries the rest.
              </p>
            ) : run.aborted ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Stopped</span>
                {error === null || error === undefined
                  ? `The run stopped early (${run.aborted}): the sets after the last one below were not tried.`
                  : `The run stopped before its first set (${run.aborted}):`}
              </p>
            ) : null}
            {error ? <p className="why">{error}</p> : null}
            {run.withdrawal_refused ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Check</span>
                This run would have hidden too many papers as withdrawn, so it hid none. A human needs to
                look.
              </p>
            ) : null}
            {notImported.length > 0 ? (
              <div className="filter-row" role="group" aria-label="Sets to show">
                <button
                  type="button"
                  className={`pill${all ? "" : " on"}`}
                  aria-pressed={!all}
                  onClick={() => setAll(false)}
                >
                  Not imported ({formatNumber(notImported.length)})
                </button>
                <button
                  type="button"
                  className={`pill${all ? " on" : ""}`}
                  aria-pressed={all}
                  onClick={() => setAll(true)}
                >
                  All sets ({formatNumber(sets.length)})
                </button>
              </div>
            ) : null}
            {sets.length === 0 ? (
              <p className="muted">This run recorded no sets.</p>
            ) : (
              <div className="table-scroll">
                <table className="data-table roomy">
                  <thead>
                    <tr>
                      <th scope="col">Set</th>
                      <th scope="col">Outcome</th>
                      <th scope="col">Why</th>
                    </tr>
                  </thead>
                  <tbody>
                    {shown.map((set, i) => {
                      const [label, tone] = outcome(set);
                      return (
                        <tr key={`${set.note_code}-${i}`}>
                          <td className="mono strong">{set.note_code}</td>
                          <td>
                            <Badge tone={tone}>{label}</Badge>
                          </td>
                          <td className="why">{why(set)}</td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            )}
            {withdrawn.length > 0 ? (
              <p className="muted">
                Hidden as withdrawn by the question bank:{" "}
                {withdrawn.map((w, i) => (
                  <span key={w.note_code}>
                    {i > 0 ? ", " : ""}
                    <span className="mono">{w.note_code}</span>
                    {w.status === null || w.status === "WITHDRAWN" ? "" : ` (${w.status})`}
                  </span>
                ))}
              </p>
            ) : null}
          </section>
        );
      }}
    </LoadView>
  );
}

export function RunDetail({ round, onFinished }: { round: number; onFinished: () => void }) {
  const { runId = "" } = useParams();
  const [params] = useSearchParams();
  const page = pageFrom(params);
  return (
    <div className="stack-14">
      <Link to={page > 1 ? `/content/imports?page=${page}` : "/content/imports"} className="text-link">
        ← All import runs
      </Link>
      <Run key={runId} runId={runId} round={round} onFinished={onFinished} />
    </div>
  );
}
