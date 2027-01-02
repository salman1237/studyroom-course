/** The questions one student gets wrong (F135), those still wrong first, in the papers or the question bank. */
import { useState } from "react";

import { api, type InsightSource } from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { counted, formatDateTime } from "../../lib/format";
import { Badge, LoadView } from "../content/common";
import { Pager, QuestionCard } from "./QuestionCard";

const PER_PAGE = 5;

function Listed({ uid, source, round }: { uid: string; source: InsightSource; round: number }) {
  const [page, setPage] = useState(1);
  const loaded = useAdminApi(api.studentQuestions(uid, source, page, PER_PAGE), round * 1000 + page);
  return (
    <LoadView loaded={loaded} what="the questions">
      {(data) =>
        data.total === 0 ? (
          <p className="muted">No wrong answer here so far.</p>
        ) : (
          <div className="stack-14">
            {data.items.map((m) => (
              <QuestionCard key={`${m.question.note_code ?? ""}${m.question.id}`} question={m.question}>
                <p>
                  Wrong {counted(m.wrong, "time")}, right {counted(m.correct, "time")}; last answered{" "}
                  {formatDateTime(m.last_at)}{" "}
                  {m.mastered ? <Badge tone="ok">Right now</Badge> : <Badge tone="bad">Still wrong</Badge>}
                </p>
              </QuestionCard>
            ))}
            <Pager
              page={page}
              pages={Math.ceil(data.total / data.per_page)}
              onPage={setPage}
              what="Pages of this student's questions"
            />
          </div>
        )
      }
    </LoadView>
  );
}

export function StudentMistakes({ uid, round }: { uid: string; round: number }) {
  const [source, setSource] = useState<InsightSource>("papers");
  return (
    <section className="card stack-14" aria-labelledby="mistakes-title">
      <div className="stack-6">
        <h3 id="mistakes-title">Questions they get wrong</h3>
        <span className="muted">Every question answered wrong at least once, those still wrong first.</span>
      </div>
      <label className="light-field">
        <span>From</span>
        <select value={source} onChange={(event) => setSource(event.target.value as InsightSource)}>
          <option value="papers">Mocks and drills</option>
          <option value="bank">Question bank</option>
        </select>
      </label>
      <Listed key={`${uid}-${source}`} uid={uid} source={source} round={round} />
    </section>
  );
}
