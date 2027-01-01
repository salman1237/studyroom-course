/** Students (F085): search by username, each student's courses, attempts and progress, and the deletion of a
 * student's course data on a deletion request, recorded with who and when. Console admins and guide editors are
 * staff and left out of the list (as in the overview's count). */
import { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams, useSearchParams } from "react-router";

import { api, type DeletionRecord, type StudentPage } from "../api/client";
import { useAdminApi } from "../api/useApi";
import { counted, formatDateTime, formatNumber } from "../lib/format";
import { LoadView } from "./content/common";
import { AccountDeletions } from "./students/AccountDeletions";
import { StudentView } from "./students/StudentView";

export const PER_PAGE = 20;
const DELETIONS_SHOWN = 20;

function pageFrom(params: URLSearchParams): number {
  const n = Number(params.get("page"));
  return Number.isInteger(n) && n >= 1 ? n : 1;
}

/** `?q=…&page=…` as the address keeps them, so a student's page keeps the list it came from. */
function listQuery(q: string, page: number): string {
  const params = new URLSearchParams();
  if (q) params.set("q", q);
  if (page > 1) params.set("page", String(page));
  const text = params.toString();
  return text ? `?${text}` : "";
}

function shortUid(uid: string): string {
  return uid.length > 8 ? `${uid.slice(0, 8)}…` : uid;
}

function Table({ data, q, selected }: { data: StudentPage; q: string; selected: string | undefined }) {
  if (data.items.length === 0) {
    return (
      <p className="muted">
        {q
          ? `No student matches "${q}". Search by part of a username, or paste a whole uid.`
          : data.total === 0
            ? "No students yet. A student appears here after their first attempt in the app."
            : "No students on this page."}
      </p>
    );
  }
  return (
    <div className="table-scroll">
      <table className="data-table student-table">
        <caption className="sr-only">Students</caption>
        <thead>
          <tr>
            <th scope="col">Student</th>
            <th scope="col">Courses</th>
            <th scope="col" className="num">
              Mocks
            </th>
            <th scope="col" className="num">
              Drills
            </th>
            <th scope="col">Last seen (Dhaka)</th>
          </tr>
        </thead>
        <tbody>
          {data.items.map((s) => (
            <tr key={s.uid} className={selected === s.uid ? "on" : undefined}>
              <td>
                <Link
                  className="row-link"
                  to={`/students/${encodeURIComponent(s.uid)}${listQuery(q, data.page)}`}
                  aria-current={selected === s.uid ? "true" : undefined}
                >
                  {s.username ?? "No username"}
                </Link>
                <span className="sub mono block"> uid {shortUid(s.uid)}</span>
              </td>
              <td>{s.courses.length === 0 ? "—" : s.courses.map((c) => c.id).join(", ")}</td>
              <td className="num">{formatNumber(s.attempts.mock + s.attempts.ranked)}</td>
              <td className="num">{formatNumber(s.attempts.drill)}</td>
              <td>{formatDateTime(s.last_seen_at)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function List({
  q,
  page,
  round,
  selected,
  onPage,
}: {
  q: string;
  page: number;
  round: number;
  selected: string | undefined;
  onPage: (n: number) => void;
}) {
  const loaded = useAdminApi(api.students(q, page, PER_PAGE), round);
  const total = loaded.result.data?.total ?? 0;
  const pages = Math.max(1, Math.ceil(total / PER_PAGE));
  return (
    <section className="card stack-14" aria-label="Student list">
      <LoadView loaded={loaded} what="the students">
        {(data) => (
          <>
            <span className="muted">
              {q
                ? `${formatNumber(data.total)} ${data.total === 1 ? "student matches" : "students match"}`
                : `${formatNumber(data.total)} ${data.total === 1 ? "student" : "students"}, most recently seen first`}
            </span>
            <Table data={data} q={q} selected={selected} />
          </>
        )}
      </LoadView>
      {pages > 1 ? (
        <div className="pager" role="group" aria-label="Pages">
          <button
            type="button"
            className="btn btn-light small"
            disabled={page <= 1}
            onClick={() => onPage(page - 1)}
          >
            Previous
          </button>
          <span className="muted">
            Page {formatNumber(page)} of {formatNumber(pages)}
          </span>
          <button
            type="button"
            className="btn btn-light small"
            disabled={page >= pages}
            onClick={() => onPage(page + 1)}
          >
            Next
          </button>
        </div>
      ) : null}
    </section>
  );
}

function Deletions({ round }: { round: number }) {
  const loaded = useAdminApi(api.deletions(1, DELETIONS_SHOWN), round);
  return (
    <section className="card stack-14" aria-labelledby="deletions-title">
      <div className="stack-6">
        <h2 id="deletions-title">Deletions done</h2>
        <span className="muted">
          Every deletion of a student's course data from this console: who did it, when, and how much went.
          The student is kept only as a hash of their uid.
        </span>
      </div>
      <LoadView loaded={loaded} what="the deletions">
        {(data) =>
          data.total === 0 ? (
            <p className="muted">None yet.</p>
          ) : (
            <>
              <div className="table-scroll">
                <table className="data-table">
                  <caption className="sr-only">Deletions done</caption>
                  <thead>
                    <tr>
                      <th scope="col">When (Dhaka)</th>
                      <th scope="col">By</th>
                      <th scope="col" className="num">
                        Attempts
                      </th>
                      <th scope="col" className="num">
                        Reports
                      </th>
                      <th scope="col" className="num">
                        Ranked
                      </th>
                      <th scope="col">Student (uid hash)</th>
                    </tr>
                  </thead>
                  <tbody>
                    {data.items.map((d) => (
                      <tr key={d.id}>
                        <td>{formatDateTime(d.at)}</td>
                        <td>{d.by_username ?? d.by_uid}</td>
                        <td className="num">{formatNumber(d.attempts)}</td>
                        <td className="num">{formatNumber(d.reports)}</td>
                        <td className="num">{formatNumber(d.ranked)}</td>
                        <td className="mono">{d.uid_hash}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              {data.total > data.items.length ? (
                <span className="muted">
                  The latest {formatNumber(data.items.length)} of {formatNumber(data.total)}.
                </span>
              ) : null}
            </>
          )
        }
      </LoadView>
    </section>
  );
}

function SearchForm({ q, onSearch }: { q: string; onSearch: (text: string) => void }) {
  const [typed, setTyped] = useState(q);
  return (
    <form
      className="student-search"
      role="search"
      onSubmit={(event) => {
        event.preventDefault();
        onSearch(typed);
      }}
    >
      <label className="sr-only" htmlFor="student-q">
        Search students
      </label>
      <input
        id="student-q"
        type="search"
        value={typed}
        maxLength={100}
        placeholder="Part of a username, or a whole uid"
        onChange={(event) => setTyped(event.target.value)}
      />
      <button type="submit" className="btn btn-primary">
        Search
      </button>
      {q ? (
        <button type="button" className="btn btn-light" onClick={() => onSearch("")}>
          Clear
        </button>
      ) : null}
    </form>
  );
}

export function Students() {
  const { uid } = useParams();
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const q = (params.get("q") ?? "").trim();
  const page = pageFrom(params);
  const [round, setRound] = useState(0);
  const [notice, setNotice] = useState<string | null>(null);
  const detailRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    // a picked student opens below the list on narrow screens: bring it into view
    const narrow =
      typeof window.matchMedia === "function" && window.matchMedia("(max-width: 1100px)").matches;
    const el = detailRef.current;
    if (uid && narrow && el && typeof el.scrollIntoView === "function") el.scrollIntoView({ block: "start" });
  }, [uid]);

  const search = (text: string) => {
    setNotice(null);
    void navigate(`/students${listQuery(text.trim(), 1)}`);
  };

  const deleted = (record: DeletionRecord, who: string) => {
    setNotice(
      `Deleted ${who}'s course data: ${counted(record.attempts, "attempt")}, ${counted(record.reports, "question report")} and ${counted(record.ranked, "ranked mock record")}.`,
    );
    setRound((n) => n + 1);
    void navigate(`/students${listQuery(q, page)}`);
  };

  return (
    <div className="page">
      <header className="page-head page-head-row">
        <div className="stack-6">
          <span className="eyebrow">Students</span>
          <h1>Students</h1>
          <p className="muted">
            Who uses the course and how far they've got. course-service knows a student by Campus365 user id
            and username only: no email, name or phone.
          </p>
        </div>
        <div className="row-12">
          <button type="button" className="btn btn-light" onClick={() => setRound((n) => n + 1)}>
            Refresh
          </button>
        </div>
      </header>

      <AccountDeletions
        round={round}
        onClosed={(said) => {
          setNotice(said);
          setRound((n) => n + 1);
        }}
      />

      <SearchForm key={q} q={q} onSearch={search} />

      {notice ? (
        <p className="ok-line" role="status">
          {notice}
        </p>
      ) : null}

      <div className="students-split">
        <List
          key={`${q}|${page}`}
          q={q}
          page={page}
          round={round}
          selected={uid}
          onPage={(n) =>
            void navigate(`/students${uid ? `/${encodeURIComponent(uid)}` : ""}${listQuery(q, n)}`)
          }
        />
        <div ref={detailRef}>
          {uid ? (
            <StudentView key={uid} uid={uid} round={round} onDeleted={deleted} />
          ) : (
            <p className="muted">Pick a student to see their courses, attempts and progress.</p>
          )}
        </div>
      </div>

      <Deletions round={round} />
    </div>
  );
}
