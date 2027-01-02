/** One question as imported, with its key, and what students chose (F135). Read-only: a wrong key is fixed at the question
 * bank, never here. */
import type { ReactNode } from "react";

import type { AskedQuestion } from "../../api/client";
import { formatNumber, subjectName } from "../../lib/format";
import { Badge } from "../content/common";
import { ImportedHtml, ImportedSvg } from "../reports/ImportedHtml";

/** Where it is from: its paper and number, or its id in the question bank. */
export function questionRef(question: AskedQuestion): string {
  return question.note_code ? `${question.note_code} · Q${question.num ?? "?"}` : question.id;
}

export function QuestionCard({
  question,
  picked,
  students = 0,
  children,
}: {
  question: AskedQuestion;
  /** Option → how many students chose it first; left out, only the key is marked. */
  picked?: Record<string, number>;
  students?: number;
  children: ReactNode;
}) {
  return (
    <article className="card stack-14" aria-label={questionRef(question)}>
      <div className="card-head">
        <div className="stack-6">
          <span className="mono strong">{questionRef(question)}</span>
          <span className="muted">
            {subjectName(question.subject)}
            {question.chapter ? ` · ${question.chapter}` : ""}
          </span>
        </div>
        {question.verified ? null : <Badge tone="warn">Answer not verified</Badge>}
      </div>
      <div className="stack-6">{children}</div>
      {question.passage ? <ImportedHtml field={question.passage} /> : null}
      <ImportedHtml field={question.stem} className="stem" />
      {question.svg ? <ImportedSvg svg={question.svg} /> : null}
      <table className="data-table picks">
        <caption className="sr-only">
          Options{picked ? " and how many students chose each first" : ""}
        </caption>
        <tbody>
          {question.options.map((o) => (
            <tr key={o.letter}>
              <th scope="row">
                {o.letter}
                {question.right.includes(o.letter) ? (
                  <>
                    {" "}
                    <Badge tone="ok">Right</Badge>
                  </>
                ) : null}
              </th>
              <td>
                <ImportedHtml field={o.field} />
              </td>
              {picked ? (
                <td className="num">
                  {formatNumber(picked[o.letter] ?? 0)}
                  <span className="sub">
                    {" "}
                    ({students > 0 ? Math.round(((picked[o.letter] ?? 0) * 100) / students) : 0}%)
                  </span>
                </td>
              ) : null}
            </tr>
          ))}
        </tbody>
      </table>
    </article>
  );
}

export function Pager({
  page,
  pages,
  onPage,
  what,
}: {
  page: number;
  pages: number;
  onPage: (page: number) => void;
  what: string;
}) {
  if (pages <= 1) return null;
  return (
    <nav className="row-12" aria-label={what}>
      <button type="button" className="btn btn-light" disabled={page <= 1} onClick={() => onPage(page - 1)}>
        Previous
      </button>
      <span className="muted">
        Page {formatNumber(page)} of {formatNumber(pages)}
      </span>
      <button
        type="button"
        className="btn btn-light"
        disabled={page >= pages}
        onClick={() => onPage(page + 1)}
      >
        Next
      </button>
    </nav>
  );
}
