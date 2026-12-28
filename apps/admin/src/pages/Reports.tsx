/** Question reports (F084): the queue students fill from the app (F061), each report with the question exactly as
 * imported in the release the student saw, its key, and how the attempts of that release answered it. Staff mark a
 * report done; a real error is fixed at the question bank and the next import corrects it and re-marks attempts.
 * Who reported is never shown. */
import { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams, useSearchParams } from "react-router";

import {
  api,
  ApiError,
  type AdminReport,
  type AdminReportDetail,
  type AdminReportList,
  type ReportStatus,
} from "../api/client";
import { useAdminApi } from "../api/useApi";
import { useAuth } from "../auth/AuthContext";
import { formatDateTime, formatNumber } from "../lib/format";
import { Badge, type LoadedApi, LoadView, type Tone } from "./content/common";
import { ImportedHtml, ImportedSvg } from "./reports/ImportedHtml";

const FILTERS: { id: ReportStatus; label: string }[] = [
  { id: "open", label: "Open" },
  { id: "done", label: "Done" },
  { id: "all", label: "All" },
];

export const REASONS: Record<AdminReport["reason"], [string, Tone]> = {
  wrong_answer: ["Wrong answer", "warn"],
  wrong_question: ["Wrong question", "bad"],
  typo: ["Typo", "indigo"],
  image: ["Image", "indigo"],
  other: ["Other", "muted"],
};

function statusFrom(params: URLSearchParams): ReportStatus {
  const value = params.get("status");
  return value === "done" || value === "all" ? value : "open";
}

function query(status: ReportStatus): string {
  return status === "open" ? "" : `?status=${status}`;
}

function Queue({
  loaded,
  status,
  selected,
}: {
  loaded: LoadedApi<AdminReportList>;
  status: ReportStatus;
  selected: string | null;
}) {
  return (
    <LoadView loaded={loaded} what="the reports">
      {(data) =>
        data.items.length === 0 ? (
          <p className="muted">
            {status === "open" ? "No open reports. Students' reports appear here." : "No reports here."}
          </p>
        ) : (
          <ul className="queue" aria-label="Reports">
            {data.items.map((r) => {
              const [label, tone] = REASONS[r.reason];
              const on = selected === r.report_id;
              return (
                <li key={r.report_id}>
                  <Link
                    to={`/reports/${r.report_id}${query(status)}`}
                    className={`queue-item${on ? " on" : ""}`}
                    aria-current={on ? "true" : undefined}
                  >
                    <span className="queue-top">
                      <span className="mono strong">
                        {r.note_code} · Q{r.num}
                      </span>
                      <Badge tone={tone}>{label}</Badge>
                    </span>
                    <span className="queue-note">{r.note ?? label}</span>
                    <span className="sub">
                      {r.status === "done" ? "Done" : "Open"} · {formatDateTime(r.updated_at)}
                      {r.reporters > 1 ? ` · ${formatNumber(r.reporters)} students reported it` : ""}
                    </span>
                  </Link>
                </li>
              );
            })}
          </ul>
        )
      }
    </LoadView>
  );
}

function Answers({ detail }: { detail: AdminReportDetail }) {
  const { answers, question } = detail;
  if (answers.attempts === 0) {
    return <p className="muted">No attempt of this release has this question yet.</p>;
  }
  const top = Math.max(1, ...Object.values(answers.picked), answers.blank);
  const rows: [string, number, boolean][] = [
    // the question's own options: A-D, or A-E on a five-option question (F105)
    ...question.options.map(({ letter: l }): [string, number, boolean] => [
      l,
      answers.picked[l] ?? 0,
      question.answer === l,
    ]),
    ["Blank", answers.blank, false],
  ];
  return (
    <div className="stack-6">
      <p>
        <strong>{formatNumber(answers.attempts)}</strong> attempts of this release have this question;{" "}
        {formatNumber(answers.right)} answered it right and {formatNumber(answers.wrong)} wrong.
      </p>
      <table className="data-table picks">
        <caption className="sr-only">How many picked each option</caption>
        <thead>
          <tr>
            <th scope="col">Option</th>
            <th scope="col" className="num">
              Picked
            </th>
            <th scope="col">
              <span className="sr-only">Share</span>
            </th>
          </tr>
        </thead>
        <tbody>
          {rows.map(([label, n, key]) => (
            <tr key={label}>
              <th scope="row">
                {label}
                {key ? (
                  <>
                    {" "}
                    <Badge tone="ok">Key</Badge>
                  </>
                ) : null}
              </th>
              <td className="num">{formatNumber(n)}</td>
              <td className="pick-bar-cell" aria-hidden="true">
                <span className={`pick-bar${key ? " key" : ""}`} style={{ width: `${(n / top) * 100}%` }} />
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function Detail({ reportId, round, onDone }: { reportId: string; round: number; onDone: () => void }) {
  const loaded = useAdminApi(api.report(reportId), round);
  const { state, expire } = useAuth();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);

  const markDone = async () => {
    if (state.status !== "signedIn") return;
    setBusy(true);
    setMessage(null);
    try {
      await api.reportDone(state.token, reportId);
      setMessage({ ok: true, text: "Marked done." });
      onDone();
    } catch (error) {
      if (error instanceof ApiError && (error.status === 401 || error.status === 403)) {
        expire(error.status === 403 ? "notAdmin" : "expired");
        return;
      }
      setMessage({
        ok: false,
        text: error instanceof ApiError ? error.message : "Something went wrong. Try again.",
      });
    } finally {
      setBusy(false);
    }
  };

  return (
    <LoadView loaded={loaded} what="the report">
      {(detail) => {
        const { report, question } = detail;
        const [label, tone] = REASONS[report.reason];
        return (
          <article className="card stack-14 report" aria-labelledby="report-title">
            <div className="card-head">
              <div className="stack-6">
                <span className="eyebrow">
                  {report.note_code} · release {report.release} · Question {report.num}
                  {question.subject ? ` · ${question.subject}` : ""}
                </span>
                <h2 id="report-title">{label}</h2>
                <span className="muted">
                  {report.status === "done"
                    ? `Done${report.done_by_username ? ` by ${report.done_by_username}` : ""}${report.done_at ? ` · ${formatDateTime(report.done_at)}` : ""}`
                    : `Open · reported ${formatDateTime(report.created_at)}`}
                  {report.updated_at !== report.created_at
                    ? ` · last sent ${formatDateTime(report.updated_at)}`
                    : ""}
                  {report.reporters > 1 ? ` · ${formatNumber(report.reporters)} students reported it` : ""}
                </span>
              </div>
              <Badge tone={tone}>{label}</Badge>
            </div>

            {detail.current_release && detail.current_release !== report.release ? (
              <p className="warn-line" role="status">
                <span className="warn-badge">Newer</span>
                Release {detail.current_release} is live now. This is the release the student saw (
                {report.release}).
              </p>
            ) : null}

            <section className="question-box stack-14" aria-label="The question as imported">
              {question.held ? <Badge tone="muted">Held: shown as under review, never scored</Badge> : null}
              {question.bonus ? (
                <p className="muted">
                  <Badge tone="indigo">Bonus</Badge> {question.bonus_reason}
                </p>
              ) : question.held && question.bonus_reason ? (
                <p className="muted">
                  Imported with a bonus reason ({question.bonus_reason}), but held wins: it is never scored.
                </p>
              ) : null}
              {question.stem ? <ImportedHtml field={question.stem} className="stem" /> : null}
              {question.svg ? <ImportedSvg svg={question.svg} /> : null}
              <ol className="options" aria-label="Options">
                {question.options.map((o) => (
                  <li key={o.letter} className={`option${question.answer === o.letter ? " key" : ""}`}>
                    <span className="option-letter" aria-hidden="true">
                      {o.letter}
                    </span>
                    <span className="sr-only">Option {o.letter}</span>
                    <ImportedHtml field={o.field} />
                    {question.answer === o.letter ? <Badge tone="ok">Key</Badge> : null}
                  </li>
                ))}
              </ol>
              {question.answer === null ? (
                <p className="muted">No key: a held or bonus question has none.</p>
              ) : null}
              {question.explanation ? (
                <details className="explanation">
                  <summary>Explanation as imported</summary>
                  <ImportedHtml field={question.explanation} />
                </details>
              ) : null}
            </section>

            <section className="stack-6" aria-labelledby="note-title">
              <h3 id="note-title">Student's note</h3>
              <p className="student-note">{report.note ?? "No note: only the reason."}</p>
            </section>

            <section className="stack-6" aria-labelledby="touch-title">
              <h3 id="touch-title">How the attempts answered it</h3>
              <Answers detail={detail} />
            </section>

            <div className="row-12 report-actions">
              {message ? (
                <span role={message.ok ? "status" : "alert"} className={message.ok ? "muted" : "error-text"}>
                  {message.text}
                </span>
              ) : null}
              {report.status === "open" ? (
                <button
                  type="button"
                  className="btn btn-primary"
                  disabled={busy}
                  onClick={() => void markDone()}
                >
                  {busy ? "Marking…" : "Mark done"}
                </button>
              ) : null}
            </div>
            <p className="muted note-small">
              Nothing here changes the question. A real error goes to the question bank team; the next import
              brings the corrected release and re-marks the attempts.
            </p>
          </article>
        );
      }}
    </LoadView>
  );
}

/** One status's queue and the report beside it (the picked one, or the first): one fetch of the list for both. */
function Body({
  status,
  reportId,
  round,
  onDone,
}: {
  status: ReportStatus;
  reportId: string | undefined;
  round: number;
  onDone: () => void;
}) {
  const list = useAdminApi(api.reports(status), round);
  const id = reportId ?? list.result.data?.items[0]?.report_id ?? null;
  const detailRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    // one column (narrow screens): a picked report opens below the queue, so bring it into view
    const narrow =
      typeof window.matchMedia === "function" && window.matchMedia("(max-width: 1100px)").matches;
    if (reportId && narrow) {
      const el = detailRef.current;
      if (el && typeof el.scrollIntoView === "function") el.scrollIntoView({ block: "start" });
    }
  }, [reportId]);
  return (
    <div className="reports-split">
      <section className="card queue-card" aria-label="Report queue">
        <Queue loaded={list} status={status} selected={id} />
      </section>
      <div ref={detailRef}>
        {id !== null ? (
          <Detail key={id} reportId={id} round={round} onDone={onDone} />
        ) : list.result.status === "ok" && list.result.data.items.length > 0 ? (
          <p className="muted">Pick a report to see the question.</p>
        ) : null}
      </div>
    </div>
  );
}

export function Reports() {
  const { reportId } = useParams();
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const status = statusFrom(params);
  const [round, setRound] = useState(0);
  const refresh = () => setRound((n) => n + 1);

  return (
    <div className="page">
      <header className="page-head page-head-row">
        <div className="stack-6">
          <span className="eyebrow">Question reports</span>
          <h1>Question reports</h1>
          <p className="muted">
            Students flag a question they think is wrong. Check it against the source; a real error goes to
            the question bank team, and the next import corrects it and re-marks attempts.
          </p>
        </div>
        <div className="row-12">
          <button type="button" className="btn btn-light" onClick={refresh}>
            Refresh
          </button>
        </div>
      </header>

      <div className="filter-row" role="group" aria-label="Reports to show">
        {FILTERS.map((f) => (
          <button
            key={f.id}
            type="button"
            className={`pill${status === f.id ? " on" : ""}`}
            aria-pressed={status === f.id}
            // a new filter starts at its first report: the open one may not be in that queue
            onClick={() => void navigate(`/reports${query(f.id)}`)}
          >
            {f.label}
          </button>
        ))}
      </div>

      <Body key={status} status={status} reportId={reportId} round={round} onDone={refresh} />
    </div>
  );
}
