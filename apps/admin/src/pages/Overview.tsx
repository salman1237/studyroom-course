import { useState } from "react";
import { Link } from "react-router";

import { api, type AdminOverview, type ImportRunSummary } from "../api/client";
import { useAdminApi } from "../api/useApi";
import { useAuth } from "../auth/AuthContext";
import { formatDateTime, formatNumber, formatToday, greeting } from "../lib/format";
import { AttemptsChart, KINDS, type Kind } from "./overview/AttemptsChart";

function Tile({ label, value, children }: { label: string; value: number; children: React.ReactNode }) {
  return (
    <div className="card tile rise">
      <span className="tile-label">{label}</span>
      <span className="tile-value">{formatNumber(value)}</span>
      <span className="tile-sub">{children}</span>
    </div>
  );
}

function runState(run: ImportRunSummary): string {
  if (run.finished_at === null) return `running since ${formatDateTime(run.started_at)}`;
  if (run.aborted)
    return `stopped early (${run.aborted}) at ${formatDateTime(run.finished_at)}; later sets not tried`;
  return `finished ${formatDateTime(run.finished_at)}`;
}

const MODE_NAME: Record<string, string> = { all: "Daily sync", demo: "Demo papers", sets: "Chosen papers" };

/** Why the sets of a run weren't imported: refused by the checks, failed (fetch/storage), or not split. */
function notImported(run: ImportRunSummary): string {
  if (run.sets_failed === 0) return "every set imported";
  const n = formatNumber(run.sets_failed);
  if (run.sets_refused === null || run.sets_errored === null) return `${n} not imported (refused or failed)`;
  const parts = [];
  if (run.sets_refused > 0) parts.push(`${formatNumber(run.sets_refused)} refused by the importer's checks`);
  if (run.sets_errored > 0) {
    parts.push(`${formatNumber(run.sets_errored)} failed (fetch, storage, file or a bug; retried next sync)`);
  }
  return `${n} not imported: ${parts.join(", ")}`;
}

function ImportCard({ imports }: { imports: AdminOverview["imports"] }) {
  const full = imports.last_full_run;
  const tried = full ? full.sets_ok + full.sets_failed : 0;
  const share = full && tried > 0 ? (full.sets_ok / tried) * 100 : 0;
  return (
    <section className="card stack-14" aria-labelledby="imports-title">
      <h2 id="imports-title">Question bank sync</h2>
      {imports.sync_overdue ? (
        <p className="warn-line" role="status">
          <span className="warn-badge">Late</span>
          {full
            ? "No daily sync has finished since the last scheduled time. The catalogue may be unreachable, or catalog-sync isn't running."
            : "No daily sync has finished yet. The catalogue may be unreachable, or catalog-sync isn't running."}
        </p>
      ) : null}
      {full?.withdrawal_refused ? (
        <p className="warn-line" role="status">
          <span className="warn-badge">Check</span>
          The last daily sync would have hidden too many papers as withdrawn, so it hid none. A human needs to
          look (import --all --allow-mass-withdrawal once the catalogue is confirmed).
        </p>
      ) : null}
      {full ? (
        <>
          <p className="big-line">
            <strong>{formatNumber(full.sets_ok)}</strong>
            {full.aborted
              ? ` sets imported before the run stopped early, after ${formatNumber(tried)}`
              : ` of ${formatNumber(tried)} published sets imported`}
          </p>
          <div
            className="meter"
            role="img"
            aria-label={`${formatNumber(full.sets_ok)} of ${formatNumber(tried)} sets imported, ${formatNumber(full.sets_failed)} not imported`}
          >
            <span className="meter-fill" style={{ width: `${share}%` }} />
          </div>
          <p className="muted">
            {notImported(full)}, in the last daily sync ({runState(full)}). Answer keys are never edited here.
          </p>
        </>
      ) : imports.sync_overdue ? null : (
        <p className="muted">No daily sync has finished yet.</p>
      )}
      <dl className="facts">
        <div>
          <dt>Last run</dt>
          <dd>
            {imports.last_run
              ? `${MODE_NAME[imports.last_run.mode] ?? imports.last_run.mode}, ${runState(imports.last_run)}`
              : "none yet"}
          </dd>
        </div>
        <div>
          <dt>Next daily sync</dt>
          <dd>{formatDateTime(imports.next_sync_at)}</dd>
        </div>
      </dl>
      <Link to="/content" className="text-link">
        Courses, papers and refused sets →
      </Link>
    </section>
  );
}

export function Overview() {
  const { state } = useAuth();
  const { result, reload } = useAdminApi(api.overview);
  const [kind, setKind] = useState<Kind>("all");
  const [table, setTable] = useState(false);
  const data = result.data;
  const name = state.status === "signedIn" ? (state.admin.username ?? "admin") : "admin";

  return (
    <div className={`page${result.status === "loading" && data ? " refreshing" : ""}`}>
      <header className="page-head page-head-row">
        <div className="stack-6">
          {data ? <span className="eyebrow">{formatToday(data.generated_at)} · Dhaka</span> : null}
          <h1>{data ? `${greeting(data.generated_at)}, ${name}` : "Overview"}</h1>
          <p className="muted">Everything students see in the app, and what needs a human today.</p>
        </div>
        <div className="row-12">
          <button type="button" className="btn btn-light" onClick={reload}>
            Refresh
          </button>
          <Link to="/docs" className="btn btn-primary">
            Open API docs
          </Link>
        </div>
      </header>

      {result.status === "error" ? (
        <div className="callout-light" role="alert">
          <span>{result.message}</span>
          <button type="button" className="btn btn-light" onClick={reload}>
            Try again
          </button>
        </div>
      ) : null}

      {!data ? (
        result.status === "loading" ? (
          <p className="muted" role="status">
            Loading the overview…
          </p>
        ) : null
      ) : (
        <>
          {data.account_deletions.open > 0 ? (
            <p className="warn-line" role="status">
              <span className="warn-badge">Waiting</span>
              <span>
                {data.account_deletions.open === 1
                  ? "1 student asked for their account to be deleted"
                  : `${formatNumber(data.account_deletions.open)} students asked for their accounts to be deleted`}
                {data.account_deletions.oldest_at
                  ? `, the oldest ${formatDateTime(data.account_deletions.oldest_at)}. `
                  : ". "}
                <Link to="/students" className="text-link">
                  Handle the requests →
                </Link>
              </span>
            </p>
          ) : null}

          <section className="tiles" aria-label="Key figures">
            <Tile label="Courses live" value={data.courses.live}>
              with at least one paper students can open
            </Tile>
            <Tile label="Papers live" value={data.papers.live}>
              {data.papers.hidden > 0
                ? `${formatNumber(data.papers.hidden)} hidden (withdrawn by the question bank)`
                : "none hidden"}
            </Tile>
            <Tile label="Students" value={data.students.total}>
              {formatNumber(data.students.active_7d)} seen in the last 7 days
            </Tile>
            <Tile label="Open question reports" value={data.reports.open}>
              <Link to="/reports" className="text-link">
                Review the queue →
              </Link>
            </Tile>
          </section>

          <div className="filter-row" role="group" aria-label="Attempts to show">
            {KINDS.map((k) => (
              <button
                key={k.id}
                type="button"
                className={`pill${kind === k.id ? " on" : ""}`}
                aria-pressed={kind === k.id}
                onClick={() => setKind(k.id)}
              >
                {k.label}
              </button>
            ))}
          </div>

          <div className="split">
            <section className="card stack-14" aria-labelledby="attempts-title">
              <div className="card-head">
                <div className="stack-6">
                  <h2 id="attempts-title">Attempts handed in</h2>
                  <span className="muted">Per day in Dhaka, last 14 days</span>
                </div>
                <button
                  type="button"
                  className="btn btn-light small"
                  aria-pressed={table}
                  onClick={() => setTable((v) => !v)}
                >
                  {table ? "Show chart" : "Show table"}
                </button>
              </div>
              <AttemptsChart days={data.attempts.days} kind={kind} showTable={table} />
            </section>
            <ImportCard imports={data.imports} />
          </div>
        </>
      )}
    </div>
  );
}
