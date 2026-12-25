import { useState } from "react";
import { Link, useParams, useSearchParams } from "react-router";

import { api, type ImportRunItem, type ImportRunPage, type ImportSetResult } from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { formatDateTime, formatNumber } from "../../lib/format";
import { Badge, type LoadedApi, LoadView, type Tone } from "./common";

export const PER_PAGE = 20;

const MODE_NAME: Record<string, string> = { all: "Daily sync", demo: "Demo papers", sets: "Chosen papers" };

const STUCK_AFTER_MS = 6 * 60 * 60 * 1000; // as the overview: a run "going" longer than this died unfinished

function runState(run: ImportRunItem, now: number) {
  if (run.finished_at === null) {
    return now - Date.parse(run.started_at) < STUCK_AFTER_MS ? (
      <Badge tone="indigo">Running</Badge>
    ) : (
      <Badge tone="bad">Didn't finish</Badge>
    );
  }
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
  const [now] = useState(() => Date.now());
  if (page.items.length === 0) return <p className="muted">No import runs on this page.</p>;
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
              <td>{MODE_NAME[run.mode] ?? run.mode}</td>
              <td className="num">{formatNumber(run.sets_ok)}</td>
              <td className="num">{run.sets_refused === null ? "–" : formatNumber(run.sets_refused)}</td>
              <td className="num">
                {run.sets_errored === null ? formatNumber(run.sets_failed) : formatNumber(run.sets_errored)}
              </td>
              <td className="num">{formatNumber(run.withdrawn)}</td>
              <td>{runState(run, now)}</td>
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

export function ImportRuns({ first, round }: { first: LoadedApi<ImportRunPage>; round: number }) {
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

function Run({ runId, round }: { runId: string; round: number }) {
  const loaded = useAdminApi(api.importRun(runId), round);
  const [all, setAll] = useState(false);
  const [now] = useState(() => Date.now());
  return (
    <LoadView loaded={loaded} what="the run">
      {({ run, sets, withdrawn }) => {
        const notImported = sets.filter((s) => s.error !== null || s.outcome === "failed");
        const shown = all || notImported.length === 0 ? sets : notImported;
        return (
          <section className="card stack-14" aria-labelledby="run-title">
            <div className="card-head">
              <div className="stack-6">
                <h2 id="run-title">
                  {MODE_NAME[run.mode] ?? run.mode}, {formatDateTime(run.started_at)}
                </h2>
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
              {runState(run, now)}
            </div>
            {run.aborted ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Stopped</span>
                The run stopped early ({run.aborted}): the sets after the last one below were not tried.
              </p>
            ) : null}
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

export function RunDetail({ round }: { round: number }) {
  const { runId = "" } = useParams();
  const [params] = useSearchParams();
  const page = pageFrom(params);
  return (
    <div className="stack-14">
      <Link to={page > 1 ? `/content/imports?page=${page}` : "/content/imports"} className="text-link">
        ← All import runs
      </Link>
      <Run key={runId} runId={runId} round={round} />
    </div>
  );
}
