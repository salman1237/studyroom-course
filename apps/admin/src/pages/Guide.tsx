/** University guide (F086): the admission guide the app shows, edited on the admin guide routes (F077). Every section
 * names the sources it comes from, each source with the date it was last checked; a fact no source gives stays
 * empty. A save sends the whole document, which course-service validates like a content file; it is recorded with
 * who and when, and refused if someone saved since this copy was opened. This replaced the old /admin/guide page. */
import { useEffect, useMemo, useRef, useState } from "react";
import { Link, Route, Routes, useLocation, useNavigate, useParams, useSearchParams } from "react-router";

import { api, ApiError, type GuideChange, type GuideRow } from "../api/client";
import { useAdminApi } from "../api/useApi";
import { useAuth } from "../auth/AuthContext";
import { formatDateTime, formatNumber } from "../lib/format";
import { Badge, type LoadedApi, LoadView } from "./content/common";
import { Fields } from "./guide/Field";
import {
  blankDocument,
  CATEGORY,
  cleanDocument,
  CODE,
  DIVISION,
  isObject,
  type Json,
  type JsonObject,
  LABELS,
  OWNERSHIP,
  sourceIds,
  UNIVERSITY,
} from "./guide/spec";
import { NotFound } from "./NotFound";

const STALE: Record<string, [string, number]> = {
  "6m": ["Checked over 6 months ago", 182],
  "1y": ["Checked over a year ago", 365],
};
const DAY = 24 * 60 * 60 * 1000;
const HISTORY = 20;
const RECENT = 100;

function label(value: string): string {
  return LABELS[value] ?? value;
}

function formatDate(iso: string): string {
  return new Intl.DateTimeFormat("en-GB", {
    timeZone: "UTC",
    day: "numeric",
    month: "short",
    year: "numeric",
  }).format(new Date(`${iso}T00:00:00Z`));
}

function Filter({
  id,
  text,
  value,
  options,
  onChange,
}: {
  id: string;
  text: string;
  value: string;
  options: [string, string][];
  onChange: (value: string) => void;
}) {
  return (
    <label className="g-filter" htmlFor={id}>
      <span>{text}</span>
      <select id={id} value={value} onChange={(event) => onChange(event.target.value)}>
        <option value="">All</option>
        {options.map(([v, t]) => (
          <option key={v} value={v}>
            {t}
          </option>
        ))}
      </select>
    </label>
  );
}

function matches(row: GuideRow, params: URLSearchParams, now: number): boolean {
  const q = (params.get("q") ?? "").trim().toLowerCase();
  if (
    q &&
    !(row.id.toLowerCase().includes(q) || row.name.en.toLowerCase().includes(q) || row.name.bn.includes(q))
  ) {
    return false;
  }
  for (const key of ["ownership", "division", "category"] as const) {
    const want = params.get(key);
    if (want && row[key] !== want) return false;
  }
  const stale = STALE[params.get("stale") ?? ""];
  if (stale) {
    if (row.oldest_check === null) return true; // no readable check date: as stale as it gets
    if (now - new Date(`${row.oldest_check}T00:00:00Z`).getTime() <= stale[1] * DAY) return false;
  }
  return true;
}

function List({ loaded }: { loaded: LoadedApi<GuideRow[]> }) {
  const [params, setParams] = useSearchParams();
  const location = useLocation();
  const notice = (location.state as { notice?: string } | null)?.notice ?? null;
  const [now] = useState(() => Date.now());
  const set = (key: string, value: string) => {
    const next = new URLSearchParams(params);
    if (value) next.set(key, value);
    else next.delete(key);
    setParams(next, { replace: true });
  };
  const filtered = params.toString() !== "";
  return (
    <div className="stack-14">
      {notice ? (
        <p className="ok-line" role="status">
          {notice}
        </p>
      ) : null}
      <section className="card stack-14" aria-label="Universities">
        <div className="g-filters" role="group" aria-label="Filters">
          <label className="g-filter g-filter-grow" htmlFor="g-q">
            <span>Search</span>
            <input
              id="g-q"
              type="search"
              value={params.get("q") ?? ""}
              placeholder="Code or name, English or Bangla"
              onChange={(event) => set("q", event.target.value)}
            />
          </label>
          <Filter
            id="g-own"
            text="Public or private"
            value={params.get("ownership") ?? ""}
            options={OWNERSHIP.map((o) => [o, label(o)])}
            onChange={(v) => set("ownership", v)}
          />
          <Filter
            id="g-cat"
            text="Type"
            value={params.get("category") ?? ""}
            options={CATEGORY.map((c) => [c, label(c)])}
            onChange={(v) => set("category", v)}
          />
          <Filter
            id="g-div"
            text="Division"
            value={params.get("division") ?? ""}
            options={DIVISION.map((d) => [d, d])}
            onChange={(v) => set("division", v)}
          />
          <Filter
            id="g-stale"
            text="Sources"
            value={params.get("stale") ?? ""}
            options={Object.entries(STALE).map(([k, [t]]) => [k, t])}
            onChange={(v) => set("stale", v)}
          />
        </div>
        <LoadView loaded={loaded} what="the universities">
          {(rows) => {
            const shown = rows.filter((r) => matches(r, params, now));
            return (
              <>
                <div className="row-12 g-count">
                  <span className="muted">
                    {filtered
                      ? `${formatNumber(shown.length)} of ${formatNumber(rows.length)} universities`
                      : `${formatNumber(rows.length)} universities`}
                  </span>
                  {filtered ? (
                    <button
                      type="button"
                      className="link-btn"
                      onClick={() => setParams({}, { replace: true })}
                    >
                      Clear filters
                    </button>
                  ) : null}
                </div>
                {shown.length === 0 ? (
                  <p className="muted">
                    {rows.length === 0 ? "The guide is empty." : "No university matches."}
                  </p>
                ) : (
                  <div className="table-scroll">
                    <table className="data-table roomy">
                      <caption className="sr-only">Universities</caption>
                      <thead>
                        <tr>
                          <th scope="col">Code</th>
                          <th scope="col">Name</th>
                          <th scope="col">Type</th>
                          <th scope="col">Division</th>
                          <th scope="col" className="num">
                            Units
                          </th>
                          <th scope="col">Oldest source check</th>
                          <th scope="col">Last change</th>
                        </tr>
                      </thead>
                      <tbody>
                        {shown.map((r) => (
                          <tr key={r.id}>
                            <td>
                              <Link className="row-link mono" to={`/guide/${encodeURIComponent(r.id)}`}>
                                {r.id}
                              </Link>
                            </td>
                            <td>
                              {r.name.en}
                              <span className="sub block" lang="bn">
                                {r.name.bn}
                              </span>
                            </td>
                            <td>
                              {label(r.ownership)}
                              <span className="sub block">{label(r.category)}</span>
                            </td>
                            <td>{r.division ?? "—"}</td>
                            <td className="num">{formatNumber(r.unit_count)}</td>
                            <td>{r.oldest_check ? formatDate(r.oldest_check) : "—"}</td>
                            <td>
                              {r.edited_at ? (
                                <>Edited {formatDateTime(r.edited_at)}</>
                              ) : (
                                <span className="muted">From the content files</span>
                              )}
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </>
            );
          }}
        </LoadView>
      </section>
    </div>
  );
}

function ChangesTable({ changes, withUniversity }: { changes: GuideChange[]; withUniversity: boolean }) {
  if (changes.length === 0) return <p className="muted">No saves in the console yet.</p>;
  return (
    <div className="table-scroll">
      <table className="data-table">
        <caption className="sr-only">Changes</caption>
        <thead>
          <tr>
            <th scope="col">When (Dhaka)</th>
            {withUniversity ? <th scope="col">University</th> : null}
            <th scope="col">What</th>
            <th scope="col">Who</th>
          </tr>
        </thead>
        <tbody>
          {changes.map((c) => (
            <tr key={c.id}>
              <td>{formatDateTime(c.at)}</td>
              {withUniversity ? (
                <td>
                  <Link className="row-link mono" to={`/guide/${encodeURIComponent(c.university_id)}`}>
                    {c.university_id}
                  </Link>
                </td>
              ) : null}
              <td>{c.action === "create" ? "Added" : "Edited"}</td>
              <td>{c.by_username ?? c.by_uid}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function Changes({ round }: { round: number }) {
  const loaded = useAdminApi(api.guideChanges(null, RECENT), round);
  return (
    <section className="card stack-14" aria-labelledby="changes-title">
      <div className="stack-6">
        <h2 id="changes-title">Recent changes</h2>
        <span className="muted">Saves in the console, newest first: who and when.</span>
      </div>
      <LoadView loaded={loaded} what="the changes">
        {(changes) => <ChangesTable changes={changes} withUniversity />}
      </LoadView>
    </section>
  );
}

function History({ id, round }: { id: string; round: number }) {
  const loaded = useAdminApi(api.guideChanges(id, HISTORY), round);
  return (
    <section className="card stack-14" aria-labelledby="history-title">
      <h2 id="history-title">Changes to {id}</h2>
      <LoadView loaded={loaded} what="the changes">
        {(changes) => <ChangesTable changes={changes} withUniversity={false} />}
      </LoadView>
    </section>
  );
}

type Problem =
  | { kind: "unreadable"; fields: string[] }
  | { kind: "code" }
  | { kind: "invalid"; problems: string[] }
  | { kind: "conflict"; message: string; edits: string }
  | { kind: "other"; message: string };

function ProblemView({
  problem,
  adding,
  onReload,
}: {
  problem: Problem;
  adding: boolean;
  onReload: () => void;
}) {
  switch (problem.kind) {
    case "unreadable":
      return (
        <div className="g-problem" role="alert">
          <p>Nothing was saved. These fields hold something that isn't a number or a date:</p>
          <ul>
            {problem.fields.map((f, i) => (
              <li key={i}>{f}</li>
            ))}
          </ul>
        </div>
      );
    case "code":
      return (
        <p className="g-problem" role="alert">
          The code must be 2 to 16 capital letters, digits or dashes, starting with a letter.
        </p>
      );
    case "invalid":
      return (
        <div className="g-problem" role="alert">
          <p>Nothing was saved. Fix these, then save again:</p>
          <ul>
            {problem.problems.map((p, i) => (
              <li key={i}>{p}</li>
            ))}
          </ul>
        </div>
      );
    case "conflict":
      return (
        <div className="g-problem stack-6" role="alert">
          <p>{problem.message} Your edits are below as JSON, so you can copy them first.</p>
          <textarea readOnly aria-label="Your edits as JSON" value={problem.edits} rows={8} />
          <div>
            <button type="button" className="btn btn-light small" onClick={onReload}>
              {adding ? "Open the saved university" : "Reload the saved version"}
            </button>
          </div>
        </div>
      );
    case "other":
      return (
        <p className="g-problem" role="alert">
          Nothing was saved: {problem.message}
        </p>
      );
  }
}

function problemsFrom(details: Record<string, unknown>): string[] {
  const problems = details["problems"];
  return Array.isArray(problems) ? problems.map(String) : [];
}

function Editor({
  id,
  initial,
  version,
  meta,
  onReload,
  onSaved,
}: {
  id: string | null;
  initial: JsonObject;
  version: string | null;
  meta: string | null;
  /** After a conflict: open the saved version of [code] (the one being edited, or the code an add ran into). */
  onReload: (code: string) => void;
  /** After a save: the list is fetched again, so it shows what was just saved. */
  onSaved: () => void;
}) {
  const { state, expire } = useAuth();
  const navigate = useNavigate();
  const [doc, setDoc] = useState<JsonObject>(initial);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<Problem | null>(null);
  const [target, setTarget] = useState(id ?? "");
  const ids = useMemo(() => sourceIds(doc), [doc]);
  const formRef = useRef<HTMLFormElement>(null);
  const problemRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    // the problem is shown above the form, Save is at the bottom: bring it into view and say it
    const el = problemRef.current;
    if (problem && el) {
      if (typeof el.scrollIntoView === "function") el.scrollIntoView({ block: "center" });
      el.focus();
    }
  }, [problem]);

  const save = async () => {
    if (state.status !== "signedIn") return;
    setProblem(null);
    // a half-typed or half-cleared date reads as "" in the browser: refuse, never drop the stored date silently
    const badDates = Array.from(
      formRef.current?.querySelectorAll<HTMLInputElement>('input[type="date"]') ?? [],
    )
      .filter((input) => input.validity.badInput)
      .map((input) => input.labels?.[0]?.textContent ?? "A date");
    const cleaned = cleanDocument(doc);
    const unreadable = [...(cleaned.ok ? [] : cleaned.unreadable), ...badDates];
    if (!cleaned.ok || unreadable.length > 0) {
      setProblem({ kind: "unreadable", fields: unreadable });
      return;
    }
    const code = id ?? (typeof cleaned.doc["id"] === "string" ? cleaned.doc["id"] : "");
    setTarget(code);
    if (!CODE.test(code)) {
      setProblem({ kind: "code" });
      return;
    }
    setBusy(true);
    try {
      const saved = await api.saveGuideUniversity(state.token, code, cleaned.doc, version);
      onSaved();
      void navigate("/guide", {
        state: {
          notice: saved.changed
            ? `${code} saved. The app shows it on its next refresh.`
            : `${code} had no changes.`,
        },
      });
    } catch (error) {
      setBusy(false);
      if (error instanceof ApiError && (error.status === 401 || error.status === 403)) {
        expire(error.status === 403 ? "notAdmin" : "expired");
        return;
      }
      if (error instanceof ApiError && error.code === "document_invalid") {
        setProblem({ kind: "invalid", problems: problemsFrom(error.details) });
      } else if (error instanceof ApiError && error.code === "edit_conflict") {
        setProblem({
          kind: "conflict",
          message:
            id === null ? `${code} is already in the guide: open it to edit it instead.` : error.message,
          edits: JSON.stringify(cleaned.doc, null, 2),
        });
      } else {
        setProblem({
          kind: "other",
          message: error instanceof ApiError ? error.message : "something went wrong. Try again.",
        });
      }
    }
  };

  return (
    <form
      ref={formRef}
      className="card stack-14 g-editor"
      aria-labelledby="editor-title"
      onSubmit={(event) => {
        event.preventDefault();
        void save();
      }}
    >
      <div className="stack-6">
        <h2 id="editor-title">{id === null ? "Add a university" : `Edit ${id}`}</h2>
        {meta ? <span className="muted">{meta}</span> : null}
        <p className="g-hint">
          Every section names the sources it comes from (their ids, listed under Sources at the bottom, each
          with the date it was last checked). Leave a fact empty when no source gives it: never guess. Saving
          is refused if the document isn't valid.
        </p>
      </div>
      {problem ? (
        <div ref={problemRef} tabIndex={-1} className="g-problem-wrap">
          <ProblemView problem={problem} adding={id === null} onReload={() => onReload(target)} />
        </div>
      ) : null}
      <Fields
        spec={UNIVERSITY}
        value={doc}
        onChange={(v: Json | undefined) => setDoc(isObject(v) ? v : {})}
        ctx={{ editing: id !== null, sourceIds: ids }}
      />
      <div className="g-actions row-12">
        <button type="submit" className="btn btn-primary" disabled={busy}>
          {busy ? "Saving…" : id === null ? "Add to the guide" : "Save"}
        </button>
        <Link className="btn btn-light" to="/guide">
          Cancel
        </Link>
      </div>
    </form>
  );
}

function EditRoute({ onSaved }: { onSaved: () => void }) {
  const { id = "" } = useParams();
  // one university per mount: going from one to another loads the other
  return <Edit key={id} id={id} onSaved={onSaved} />;
}

/** One university's editor. It reloads only when asked after a conflict: nothing else may replace an open
 * editor and lose what the admin typed. */
function Edit({ id, onSaved }: { id: string; onSaved: () => void }) {
  const [reload, setReload] = useState(0);
  const loaded = useAdminApi(api.guideUniversity(id), reload);
  return (
    <div className="stack-14">
      <Link to="/guide" className="text-link">
        ← All universities
      </Link>
      <LoadView loaded={loaded} what="the university">
        {(stored) => (
          <Editor
            key={stored.version}
            id={id}
            initial={stored.doc as JsonObject}
            version={stored.version}
            meta={
              stored.edited_at
                ? `Last saved in the console ${formatDateTime(stored.edited_at)} by ${stored.edited_by ?? "someone"}.`
                : "As loaded from the content files; nobody has edited it in the console yet."
            }
            onReload={() => setReload((n) => n + 1)}
            onSaved={onSaved}
          />
        )}
      </LoadView>
      <History id={id} round={reload} />
    </div>
  );
}

function Add({ onSaved }: { onSaved: () => void }) {
  const navigate = useNavigate();
  return (
    <div className="stack-14">
      <Link to="/guide" className="text-link">
        ← All universities
      </Link>
      <Editor
        id={null}
        initial={blankDocument()}
        version={null}
        meta={null}
        onReload={(code) => void navigate(`/guide/${encodeURIComponent(code)}`)}
        onSaved={onSaved}
      />
    </div>
  );
}

export function Guide() {
  const list = useAdminApi(api.guideUniversities);
  const [round, setRound] = useState(0);
  const { pathname } = useLocation();
  const onList = pathname === "/guide";
  const onChanges = pathname === "/guide/changes";
  return (
    <div className="page">
      <header className="page-head page-head-row">
        <div className="stack-6">
          <span className="eyebrow">University guide</span>
          <h1>University guide</h1>
          <p className="muted">
            The admission guide the app shows: each university's profile, location, units with dates and fees,
            halls, departments, rankings, routes and living costs, every fact with its sources.
          </p>
        </div>
        <div className="row-12">
          {onList ? (
            <>
              <Link className="btn btn-light" to="/guide/changes">
                Recent changes
              </Link>
              <Link className="btn btn-primary" to="/guide/new">
                Add university
              </Link>
            </>
          ) : null}
          {onList || onChanges ? (
            // not on an editor: a refresh there could replace what the admin is typing
            <button
              type="button"
              className="btn btn-light"
              onClick={() => {
                setRound((n) => n + 1);
                list.reload();
              }}
            >
              Refresh
            </button>
          ) : null}
        </div>
      </header>
      <Routes>
        <Route index element={<List loaded={list} />} />
        <Route path="new" caseSensitive element={<Add onSaved={list.reload} />} />
        <Route
          path="changes"
          caseSensitive
          element={
            <div className="stack-14">
              <Link to="/guide" className="text-link">
                ← All universities
              </Link>
              <Changes round={round} />
            </div>
          }
        />
        <Route path=":id" element={<EditRoute onSaved={list.reload} />} />
        <Route path="*" element={<NotFound />} />
      </Routes>
      {onList ? (
        <p className="muted note-small">
          <Badge tone="muted">Note</Badge> The app downloads the whole guide and keeps it offline; a save
          reaches students on their next refresh.
        </p>
      ) : null}
    </div>
  );
}
