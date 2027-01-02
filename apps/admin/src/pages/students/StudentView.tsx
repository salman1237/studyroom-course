/** One student in the console (F085): their courses with the progress their app shows, their latest attempts, and
 * the deletion of their course data on a deletion request (confirmed by typing the username). course-service knows
 * a student by Campus365 uid and username only: no email, name or phone. */
import { useState } from "react";

import {
  api,
  ApiError,
  type DeletionRecord,
  type Performance,
  type StudentAttempt,
  type StudentCourseProgress,
  type StudentDetail,
} from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { useAuth } from "../../auth/AuthContext";
import { counted, formatDateTime, formatNumber } from "../../lib/format";
import { Badge, LoadView } from "../content/common";

export const MODE_NAME: Record<string, string> = {
  mock: "Mock",
  practice: "Practice",
  drill: "Drill",
  ranked: "Ranked mock",
};

/** What the admin types to confirm: the username as stored, or the uid when the student has none. */
export function confirmationFor(student: { uid: string; username: string | null }): string {
  return student.username ? student.username : student.uid;
}

function percent(value: string | null | undefined): string {
  return value === null || value === undefined ? "—" : `${value}%`;
}

function result(a: StudentAttempt): string {
  if (a.mark !== null && a.percent !== null) return `${a.mark} (${a.percent}%)`;
  const answered = a.counts.right + a.counts.wrong;
  return answered === 0 ? "No answers" : `${formatNumber(a.counts.right)} of ${formatNumber(answered)} right`;
}

function Course({ item }: { item: StudentCourseProgress }) {
  const { course, progress } = item;
  const title = course.title?.en ?? course.id;
  return (
    <section className="card stack-14 student-course" aria-label={title}>
      <div className="card-head">
        <div className="stack-6">
          <h3>{title}</h3>
          <span className="muted mono">{course.id}</span>
        </div>
      </div>
      {progress === null ? (
        <p className="muted">This course is no longer offered. Its attempts are still listed below.</p>
      ) : (
        <dl className="mini-tiles">
          <div>
            <dt>Mocks</dt>
            <dd>{formatNumber(progress.mock_count)}</dd>
          </div>
          <div>
            <dt>Readiness</dt>
            <dd>{progress.readiness === null ? "—" : formatNumber(progress.readiness)}</dd>
          </div>
          <div>
            <dt>Accuracy (last mocks)</dt>
            <dd>{percent(progress.readiness_inputs.accuracy)}</dd>
          </div>
          <div>
            <dt>Coverage</dt>
            <dd>{percent(progress.readiness_inputs.coverage)}</dd>
          </div>
          <div>
            <dt>Minutes, last 7 days</dt>
            <dd>{formatNumber(progress.readiness_inputs.minutes_last_7_days)}</dd>
          </div>
        </dl>
      )}
    </section>
  );
}

/** What the subject is called here: its id in words ("higher_math" → "Higher math"). */
function subjectName(id: string): string {
  const words = id.replaceAll("_", " ");
  return words.charAt(0).toUpperCase() + words.slice(1);
}

/** Everything stored of the student, in every course: mocks, drills and question-bank practice (F133). */
function PerformanceCard({ performance: p }: { performance: Performance }) {
  return (
    <section className="card stack-14" aria-labelledby="performance-title">
      <div className="stack-6">
        <h3 id="performance-title">Performance</h3>
        <span className="muted">
          Mocks, drills and question-bank practice together. Accuracy leaves out answers that are not verified
          yet ({formatNumber(p.unverified)}).
        </span>
      </div>
      <dl className="mini-tiles">
        <div>
          <dt>Questions answered</dt>
          <dd>{formatNumber(p.answered + p.unverified)}</dd>
        </div>
        <div>
          <dt>Accuracy</dt>
          <dd>{percent(p.accuracy)}</dd>
        </div>
        <div>
          <dt>Mock average / best</dt>
          <dd>
            {percent(p.mocks.average)} / {percent(p.mocks.best)}
          </dd>
        </div>
        <div>
          <dt>Bank practices</dt>
          <dd>{formatNumber(p.bank_practices)}</dd>
        </div>
        <div>
          <dt>Minutes studied</dt>
          <dd>{formatNumber(p.minutes)}</dd>
        </div>
        <div>
          <dt>Active days, last 30</dt>
          <dd>{formatNumber(p.active_days)}</dd>
        </div>
        <div>
          <dt>XP</dt>
          <dd>{formatNumber(p.xp)}</dd>
        </div>
      </dl>
      {p.by_subject.length === 0 ? null : (
        <div className="table-scroll">
          <table className="data-table">
            <caption className="sr-only">Performance by subject</caption>
            <thead>
              <tr>
                <th scope="col">Subject</th>
                <th scope="col">Answered</th>
                <th scope="col">Right</th>
                <th scope="col">Accuracy</th>
              </tr>
            </thead>
            <tbody>
              {p.by_subject.map((s) => (
                <tr key={s.subject}>
                  <td>{subjectName(s.subject)}</td>
                  <td>{formatNumber(s.answered)}</td>
                  <td>{formatNumber(s.right)}</td>
                  <td>{percent(s.accuracy)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

function Attempts({ attempts }: { attempts: StudentAttempt[] }) {
  if (attempts.length === 0) return <p className="muted">No attempts.</p>;
  return (
    <div className="table-scroll">
      <table className="data-table">
        <caption className="sr-only">Recent attempts</caption>
        <thead>
          <tr>
            <th scope="col">Handed in (Dhaka)</th>
            <th scope="col">Paper</th>
            <th scope="col">Mode</th>
            <th scope="col">Result</th>
          </tr>
        </thead>
        <tbody>
          {attempts.map((a) => (
            <tr key={a.attempt_id}>
              <td>{formatDateTime(a.submitted_at)}</td>
              <td>
                <span className="mono nowrap">{a.note_code}</span>
                <span className="sub block">release {a.release}</span>
              </td>
              <td>{MODE_NAME[a.mode] ?? a.mode}</td>
              <td>
                {result(a)}
                {a.corrected ? (
                  <>
                    {" "}
                    <Badge tone="indigo">Re-marked</Badge>
                  </>
                ) : null}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function DeleteData({
  student,
  onDeleted,
}: {
  student: StudentDetail;
  onDeleted: (record: DeletionRecord, who: string) => void;
}) {
  const { state, expire } = useAuth();
  const [open, setOpen] = useState(false);
  const [typed, setTyped] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const expected = confirmationFor(student);
  const what = student.username ? "username" : "uid";

  const cancel = () => {
    setOpen(false);
    setTyped("");
    setError(null);
  };

  const submit = async () => {
    if (state.status !== "signedIn" || typed !== expected) return;
    setBusy(true);
    setError(null);
    try {
      const record = await api.deleteStudentData(state.token, student.uid, typed);
      onDeleted(record, expected);
    } catch (e) {
      if (e instanceof ApiError && (e.status === 401 || e.status === 403)) {
        expire(e.status === 403 ? "notAdmin" : "expired");
        return;
      }
      setError(
        e instanceof ApiError && e.status === 404
          ? "This student's course data is already gone: nothing was deleted now."
          : e instanceof ApiError
            ? e.message
            : "Something went wrong. Nothing was deleted; try again.",
      );
      setBusy(false);
    }
  };

  return (
    <section className="card stack-14 danger-card" aria-labelledby="danger-title">
      <div className="stack-6">
        <h3 id="danger-title">Delete this student's course data</h3>
        <p className="muted">
          For a deletion request by email, after Campus365 confirms the account. Same as the app's "Delete my
          course data":{" "}
          {counted(
            student.attempts.mock +
              student.attempts.practice +
              student.attempts.drill +
              student.attempts.ranked,
            "attempt",
          )}{" "}
          with their answers, {counted(student.reports.total, "question report")},{" "}
          {counted(student.ranked, "ranked mock record")},{" "}
          {counted(student.performance.bank_practices, "question-bank practice")}, their XP and the student
          record. Their Campus365 account isn't touched. Can't be undone.
        </p>
      </div>
      {open ? (
        <form
          className="stack-14"
          onSubmit={(event) => {
            event.preventDefault();
            void submit();
          }}
        >
          <label className="light-field">
            <span>
              Type the {what} to confirm: <span className="mono strong">{expected}</span>
            </span>
            <input
              type="text"
              value={typed}
              autoComplete="off"
              spellCheck={false}
              autoFocus
              onChange={(event) => setTyped(event.target.value)}
            />
          </label>
          {error ? (
            <p role="alert" className="error-text">
              {error}
            </p>
          ) : null}
          <div className="row-12">
            <button type="button" className="btn btn-light" onClick={cancel} disabled={busy}>
              Cancel
            </button>
            <button type="submit" className="btn btn-danger" disabled={busy || typed !== expected}>
              {busy ? "Deleting…" : "Delete permanently"}
            </button>
          </div>
        </form>
      ) : (
        <div>
          <button type="button" className="btn btn-danger-light" onClick={() => setOpen(true)}>
            Delete course data…
          </button>
        </div>
      )}
    </section>
  );
}

export function StudentView({
  uid,
  round,
  onDeleted,
}: {
  uid: string;
  round: number;
  onDeleted: (record: DeletionRecord, who: string) => void;
}) {
  const loaded = useAdminApi(api.student(uid), round);
  return (
    <LoadView loaded={loaded} what="the student">
      {(s) => (
        <article className="stack-14" aria-labelledby="student-title">
          <section className="card stack-14">
            <div className="card-head">
              <div className="stack-6">
                <span className="eyebrow">Student</span>
                <h2 id="student-title">{s.username ?? "No username"}</h2>
                <span className="muted">
                  First seen {formatDateTime(s.first_seen_at)} · last seen {formatDateTime(s.last_seen_at)}
                </span>
              </div>
              {s.staff ? <Badge tone="indigo">Staff</Badge> : null}
            </div>
            <div className="stack-6">
              <span className="tile-label">Campus365 user id</span>
              <code className="mono uid-light">{s.uid}</code>
            </div>
            <dl className="mini-tiles">
              <div>
                <dt>Mocks</dt>
                <dd>{formatNumber(s.attempts.mock)}</dd>
              </div>
              <div>
                <dt>Practice</dt>
                <dd>{formatNumber(s.attempts.practice)}</dd>
              </div>
              <div>
                <dt>Drills</dt>
                <dd>{formatNumber(s.attempts.drill)}</dd>
              </div>
              <div>
                <dt>Ranked mocks</dt>
                <dd>{formatNumber(s.attempts.ranked)}</dd>
              </div>
              <div>
                <dt>Question reports</dt>
                <dd>
                  {formatNumber(s.reports.total)}
                  {s.reports.open > 0 ? (
                    <span className="sub"> ({formatNumber(s.reports.open)} open)</span>
                  ) : null}
                </dd>
              </div>
            </dl>
          </section>

          <PerformanceCard performance={s.performance} />

          {s.courses.length === 0 ? (
            <p className="muted">No course yet: this student hasn't handed in an attempt.</p>
          ) : (
            s.courses.map((c) => <Course key={c.course.id} item={c} />)
          )}

          <section className="card stack-14" aria-labelledby="attempts-title">
            <div className="stack-6">
              <h3 id="attempts-title">Recent attempts</h3>
              <span className="muted">
                The latest 20, newest first. Re-marked: graded again on a newer release.
              </span>
            </div>
            <Attempts attempts={s.recent_attempts} />
          </section>

          <DeleteData student={s} onDeleted={onDeleted} />
        </article>
      )}
    </LoadView>
  );
}
