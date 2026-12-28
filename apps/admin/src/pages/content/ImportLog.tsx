import { useEffect, useId, useRef, useState } from "react";
import { Link, useParams, useSearchParams } from "react-router";

import {
  api,
  type ImportRunDetail,
  type ImportSetResult,
  type PaperImport,
  type PaperImportPage,
} from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { formatDateTime, formatNumber } from "../../lib/format";
import { Badge, LoadView } from "./common";
import { outcome, runName, why } from "./runText";

/** The console page of one paper's import history (F089). */
export function paperPath(noteCode: string): string {
  return `/content/papers/${encodeURIComponent(noteCode)}`;
}

/** Codes the history route accepts (as course-service's pattern): a catalogue entry the importer rejected may have any
 * key, and a code of dots only would be folded away by the browser. Others are shown without a link. */
export function hasHistoryPage(noteCode: string): boolean {
  return /^[A-Za-z0-9_.-]{1,64}$/.test(noteCode) && /[A-Za-z0-9_]/.test(noteCode);
}

function CodeLink({ code, className }: { code: string; className: string }) {
  return hasHistoryPage(code) ? (
    <Link to={paperPath(code)} className={className}>
      {code}
    </Link>
  ) : (
    <span className={className}>{code}</span>
  );
}

type LineKind = "set" | "fallback" | "html" | "note" | "regrade" | "error";
type Line = { kind: LineKind; text: string };

/** What the importer printed for one set, line by line (as `python -m app.importer import` does). */
export function logLines(set: ImportSetResult): Line[] {
  const lines: Line[] = [];
  if (set.outcome === "failed") {
    lines.push({ kind: "set", text: `${set.note_code}  FAILED` });
  } else if (set.error !== null) {
    // the database part was stored, the bundle file wasn't written (`import --write-bundles`)
    lines.push({
      kind: "set",
      text: `${set.note_code}  FAILED  ${set.release ?? "-"}  ${set.outcome} in the DB, file not written`,
    });
  } else {
    const place = set.course_id ? `  course ${set.course_id}, twin ${set.twin_note_code ?? "-"}` : "";
    const regrade =
      set.regraded || set.regrade_not_comparable || set.regrade_failed
        ? `  re-graded ${set.regraded} attempt(s), not comparable ${set.regrade_not_comparable}, failed ${set.regrade_failed}`
        : "";
    lines.push({
      kind: "set",
      text:
        `${set.note_code}  ${set.outcome}  ${set.release ?? "-"}  ${set.questions} questions ` +
        `(${set.held} held, ${set.bonus} bonus)  maths fallbacks ${set.latex_fallbacks.length}, ` +
        `html removed in ${set.html_removed.length} field(s)${place}${regrade}`,
    });
  }
  for (const issue of set.latex_fallbacks) {
    lines.push({
      kind: "fallback",
      text: `maths fallback  ${issue.question_id} ${issue.field}: ${issue.detail}`,
    });
  }
  for (const issue of set.html_removed) {
    lines.push({
      kind: "html",
      text: `html removed    ${issue.question_id} ${issue.field}: ${issue.detail}`,
    });
  }
  for (const note of set.notes) {
    lines.push({ kind: "note", text: `note            ${note}` });
  }
  for (const reason of set.regrade_reasons) {
    lines.push({ kind: "regrade", text: `not re-graded   ${reason}` });
  }
  if (set.error !== null) lines.push({ kind: "error", text: set.error });
  return lines;
}

/** Anything a human may want to look at: not imported, maths left as MathML, HTML removed, attempts not re-graded. */
export function hasProblem(set: ImportSetResult): boolean {
  return (
    set.outcome === "failed" ||
    set.error !== null ||
    set.latex_fallbacks.length > 0 ||
    set.html_removed.length > 0 ||
    set.regrade_not_comparable > 0 ||
    set.regrade_failed > 0
  );
}

/** The run's full importer log on its page, filtered by set and by problems only (F089). */
export function RunLog({ detail }: { detail: ImportRunDetail }) {
  const { run, sets, withdrawn, withdrawal_error } = detail;
  const [query, setQuery] = useState("");
  const [problemsOnly, setProblemsOnly] = useState(false);
  const searchId = useId();
  const needle = query.trim().toLowerCase();
  const shown = sets.filter(
    (s) => (needle === "" || s.note_code.toLowerCase().includes(needle)) && (!problemsOnly || hasProblem(s)),
  );
  // a withdrawal isn't a problem (the bank stopped publishing the paper); a refused withdrawal is, and it belongs to
  // the run, not to one set, so no search hides it
  const gone = problemsOnly
    ? []
    : withdrawn.filter((w) => needle === "" || w.note_code.toLowerCase().includes(needle));
  const problems = sets.filter(hasProblem).length + (withdrawal_error ? 1 : 0);
  return (
    <section className="stack-14" aria-labelledby="log-title">
      <div className="card-head">
        <div className="stack-6">
          <h3 id="log-title">Importer log</h3>
          <span className="muted">
            Everything the importer printed for this run, set by set: maths it left as MathML, HTML it
            removed, attempts it couldn't re-grade, and the ERROR / WHY / FIX of a set it didn't import.
          </span>
        </div>
      </div>
      <div className="g-filters log-filters" role="group" aria-label="Log filters">
        <label className="g-filter g-filter-grow" htmlFor={searchId}>
          <span>Find a set</span>
          <input
            id={searchId}
            type="search"
            placeholder="Note code, e.g. DU_A_2024"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </label>
        <label className="log-check">
          <input type="checkbox" checked={problemsOnly} onChange={(e) => setProblemsOnly(e.target.checked)} />
          Problems only ({formatNumber(problems)})
        </label>
        <span className="muted">
          {formatNumber(shown.length)} of {formatNumber(sets.length)} sets
        </span>
      </div>
      {shown.length === 0 && gone.length === 0 && !withdrawal_error ? (
        <p className="muted">
          {sets.length === 0 ? "This run logged no sets." : "No set in this log matches."}
        </p>
      ) : (
        <ol className="import-log" aria-label="Importer log">
          {shown.map((set, i) => (
            <li key={`${set.note_code}-${i}`} className={hasProblem(set) ? "has-problem" : undefined}>
              {logLines(set).map((line, j) =>
                j === 0 ? (
                  <div key={j} className="log-line log-set">
                    <CodeLink code={set.note_code} className="log-code" />
                    {line.text.slice(set.note_code.length)}
                  </div>
                ) : (
                  <div key={j} className={`log-line log-${line.kind}`}>
                    {line.text}
                  </div>
                ),
              )}
            </li>
          ))}
          {gone.map((w) => (
            <li key={`withdrawn-${w.note_code}`}>
              <div className="log-line log-set">
                withdrawn{"  "}
                <CodeLink code={w.note_code} className="log-code" />
                {`  (catalogue status ${w.status ?? "WITHDRAWN"}; hidden, attempts kept)`}
              </div>
            </li>
          ))}
          {withdrawal_error ? (
            <li className="has-problem">
              <div className="log-line log-error">{withdrawal_error}</div>
            </li>
          ) : null}
          {needle === "" && !problemsOnly && run.finished_at !== null ? (
            <li>
              <div className="log-line log-summary">
                {`${run.sets_ok} of ${sets.length} set(s) imported; ${run.sets_failed} failed`}
              </div>
            </li>
          ) : null}
        </ol>
      )}
    </section>
  );
}

/** The lines under a set's own line, without its ERROR / WHY / FIX (`why` shows that). */
function detailLines(set: ImportSetResult): string[] {
  return logLines(set)
    .filter((l) => l.kind !== "set" && l.kind !== "error")
    .map((l) => l.text);
}

function historyOutcome(item: PaperImport) {
  if (item.set === null) {
    return <Badge tone="warn">Withdrawn</Badge>;
  }
  const [label, tone] = outcome(item.set);
  return (
    <>
      <Badge tone={tone}>{label}</Badge>
      {item.withdrawn ? <Badge tone="warn">Withdrawn</Badge> : null}
    </>
  );
}

function HistoryTable({ page }: { page: PaperImportPage }) {
  return (
    <div className="table-scroll">
      <table className="data-table roomy">
        <thead>
          <tr>
            <th scope="col">Run</th>
            <th scope="col">Kind</th>
            <th scope="col">Outcome</th>
            <th scope="col">What the importer said</th>
          </tr>
        </thead>
        <tbody>
          {page.items.map((item) => (
            <tr key={item.run.id}>
              <td>
                <Link className="row-link" to={`/content/imports/${item.run.id}`}>
                  {formatDateTime(item.run.started_at)}
                </Link>
              </td>
              <td>
                {runName(item.run)}
                {item.run.started_from_console && item.run.started_by_username ? (
                  <span className="sub">by {item.run.started_by_username}</span>
                ) : null}
              </td>
              <td>{historyOutcome(item)}</td>
              <td className="why">
                {item.set === null
                  ? `Hidden as withdrawn (catalogue status ${item.withdrawn?.status ?? "WITHDRAWN"}); attempts kept.`
                  : [why(item.set), ...detailLines(item.set)].join("\n")}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const HISTORY_PER_PAGE = 20;

/** /content/papers/:noteCode: every run that tried this paper or hid it, newest first (F089). */
export function PaperHistory({ round }: { round: number }) {
  const { noteCode = "" } = useParams();
  const [params, setParams] = useSearchParams();
  const n = Number(params.get("page"));
  const page = Number.isInteger(n) && n >= 1 ? n : 1;
  // the last total seen for this paper keeps the pager in place while the next page loads
  const [known, setKnown] = useState<{ noteCode: string; total: number } | null>(null);
  return (
    <History
      key={`${noteCode}:${page}`}
      noteCode={noteCode}
      page={page}
      round={round}
      knownTotal={known?.noteCode === noteCode ? known.total : 0}
      onTotal={(total) => setKnown({ noteCode, total })}
      setPage={(p) => setParams(p > 1 ? { page: String(p) } : {})}
    />
  );
}

function History({
  noteCode,
  page,
  round,
  knownTotal,
  onTotal,
  setPage,
}: {
  noteCode: string;
  page: number;
  round: number;
  knownTotal: number;
  onTotal: (total: number) => void;
  setPage: (page: number) => void;
}) {
  const loaded = useAdminApi(api.paperImports(noteCode, page, HISTORY_PER_PAGE), round);
  const loadedTotal = loaded.result.data?.total;
  const onTotalRef = useRef(onTotal);
  useEffect(() => {
    onTotalRef.current = onTotal;
  });
  useEffect(() => {
    if (loadedTotal !== undefined) onTotalRef.current(loadedTotal);
  }, [loadedTotal]);
  const total = loadedTotal ?? knownTotal;
  const pages = Math.max(1, Math.ceil(total / HISTORY_PER_PAGE));
  return (
    <div className="stack-14">
      <Link to="/content/imports" className="text-link">
        ← All import runs
      </Link>
      <section className="card stack-14" aria-labelledby="history-title">
        <div className="stack-6">
          <h2 id="history-title">
            Import history · <span className="mono">{noteCode}</span>
          </h2>
          <span className="muted">
            Every import run that tried this paper or hid it as withdrawn, newest first. Answer keys are never
            changed here: a problem in the paper is fixed at the question bank, and the next sync picks it up.
          </span>
        </div>
        <LoadView loaded={loaded} what="the paper's import history">
          {(data) =>
            data.total === 0 ? (
              <p className="muted">No import run has tried this paper yet.</p>
            ) : data.items.length === 0 ? (
              <p className="muted">
                No runs on this page.{" "}
                <button type="button" className="text-link as-link" onClick={() => setPage(1)}>
                  Go to the newest
                </button>
              </p>
            ) : (
              <HistoryTable page={data} />
            )
          }
        </LoadView>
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
    </div>
  );
}
