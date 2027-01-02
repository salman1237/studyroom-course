/** Question insights (F135): the questions students get wrong, or right, the most, with what they chose. Each student counts
 * once per question, with their first answer, marked by the key as it is now; no student is named. A question nearly everyone
 * gets wrong may be hard, or its key may be wrong: that is fixed at the question bank, and the next import brings it here. */
import { useEffect, useState } from "react";
import { useSearchParams } from "react-router";

import { api, type InsightSource, type QuestionInsights } from "../api/client";
import { useAdminApi } from "../api/useApi";
import { counted, formatNumber, subjectName } from "../lib/format";
import { LoadView } from "./content/common";
import { Pager, QuestionCard } from "./insights/QuestionCard";

const PER_PAGE = 10;
const AT_LEAST = [1, 5, 20, 100];
/** One student's answer says little about a question. */
const USUAL = 5;

type Asked = Parameters<typeof api.questionInsights>[0];

function whole(value: string | null, otherwise: number): number {
  const n = Number(value);
  return value !== null && Number.isInteger(n) && n >= 1 ? n : otherwise;
}

/** The list for one set of choices. Made anew for each (its key), so an older list never stands under newer choices. */
function Listed({
  asked,
  onPage,
  onLoaded,
}: {
  asked: Asked;
  onPage: (page: number) => void;
  onLoaded: (data: QuestionInsights) => void;
}) {
  const loaded = useAdminApi(api.questionInsights(asked));
  const data = loaded.result.data;
  useEffect(() => {
    if (data) onLoaded(data);
  }, [data, onLoaded]);
  return (
    <LoadView loaded={loaded} what="the questions">
      {(found) =>
        found.total === 0 ? (
          <p className="muted">
            {asked.atLeast > 1
              ? `No question like this has been answered by ${asked.atLeast} students yet. Ask for fewer students to see more.`
              : "No question like this has been answered yet."}
          </p>
        ) : (
          <div className="stack-14">
            <p className="muted">{counted(found.total, "question")}</p>
            {found.items.map((i) => (
              <QuestionCard
                key={`${i.question.note_code ?? ""}${i.question.id}`}
                question={i.question}
                picked={i.picked}
                students={i.students}
              >
                <p>
                  <strong>{i.accuracy}% right</strong> · {formatNumber(i.correct)} of{" "}
                  {counted(i.students, "student")}
                  {i.top_wrong ? ` · wrong option chosen most: ${i.top_wrong}` : ""}
                </p>
              </QuestionCard>
            ))}
            <Pager
              page={asked.page}
              pages={Math.ceil(found.total / found.per_page)}
              onPage={onPage}
              what="Pages of questions"
            />
          </div>
        )
      }
    </LoadView>
  );
}

/** Every option there is, and the chosen one even when the list doesn't have it: a filter in force is always seen. */
function withChosen(options: string[], chosen: string): string[] {
  return chosen && !options.includes(chosen) ? [chosen, ...options] : options;
}

export function Insights() {
  const [params, setParams] = useSearchParams();
  const [known, setKnown] = useState<{ subjects: string[]; universities: string[] }>({
    subjects: [],
    universities: [],
  });
  const source: InsightSource = params.get("source") === "bank" ? "bank" : "papers";
  const order = params.get("order") === "easiest" ? "easiest" : "hardest";
  const subject = params.get("subject") ?? "";
  const university = params.get("university") ?? "";
  const atLeast = whole(params.get("at_least"), USUAL);
  const page = whole(params.get("page"), 1);
  const asked: Asked = { source, order, subject, university, atLeast, page, perPage: PER_PAGE };

  /** Changes one choice; the list starts at its first page again. */
  const choose = (name: string, value: string) => {
    const next = new URLSearchParams(params);
    if (name !== "page") next.delete("page");
    if (name === "source") {
      next.delete("subject");
      next.delete("university");
    }
    if (value) next.set(name, value);
    else next.delete(name);
    setParams(next);
  };

  return (
    <div className="stack-14">
      <section className="card stack-14" aria-labelledby="insights-title">
        <div className="stack-6">
          <h1 id="insights-title">Question insights</h1>
          <p className="muted">
            Each student counts once per question, with their first answer, marked by today&apos;s key. Staff
            are left out, and so are answers to a question that read differently then. The Bangla and English
            papers of one test count apart. If nearly everyone gets a question wrong, check its key at the
            question bank too.
          </p>
        </div>
        <div className="row-12">
          <label className="light-field">
            <span>From</span>
            <select value={source} onChange={(event) => choose("source", event.target.value)}>
              <option value="papers">Mocks and drills</option>
              <option value="bank">Question bank</option>
            </select>
          </label>
          <label className="light-field">
            <span>Show first</span>
            <select value={order} onChange={(event) => choose("order", event.target.value)}>
              <option value="hardest">Most often wrong</option>
              <option value="easiest">Most often right</option>
            </select>
          </label>
          <label className="light-field">
            <span>Subject</span>
            <select value={subject} onChange={(event) => choose("subject", event.target.value)}>
              <option value="">All subjects</option>
              {withChosen(known.subjects, subject).map((s) => (
                <option key={s} value={s}>
                  {subjectName(s)}
                </option>
              ))}
            </select>
          </label>
          <label className="light-field">
            <span>University</span>
            <select value={university} onChange={(event) => choose("university", event.target.value)}>
              <option value="">All universities</option>
              {withChosen(known.universities, university).map((code) => (
                <option key={code} value={code}>
                  {code.replaceAll("_", " ")}
                </option>
              ))}
            </select>
          </label>
          <label className="light-field">
            <span>Answered by at least</span>
            <select value={atLeast} onChange={(event) => choose("at_least", event.target.value)}>
              {AT_LEAST.map((n) => (
                <option key={n} value={n}>
                  {counted(n, "student")}
                </option>
              ))}
            </select>
          </label>
        </div>
      </section>
      <Listed
        key={JSON.stringify(asked)}
        asked={asked}
        onPage={(p) => choose("page", String(p))}
        onLoaded={setKnown}
      />
    </div>
  );
}
