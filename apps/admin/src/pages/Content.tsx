/** Courses & papers (F083), read-only: what the importer stored, its runs, and the ranked-only list. Questions,
 * options and answer keys are never shown or editable here: they change only through the importer. */
import { useState } from "react";
import { Link, Route, Routes, useLocation } from "react-router";

import { api } from "../api/client";
import { useAdminApi } from "../api/useApi";
import { formatNumber } from "../lib/format";
import { CourseDetail } from "./content/CourseDetail";
import { Courses } from "./content/Courses";
import { PaperHistory } from "./content/ImportLog";
import { ImportRuns, PER_PAGE, RunDetail } from "./content/Imports";
import { Ranked } from "./content/Ranked";
import { NotFound } from "./NotFound";

function Tab({ to, label, count }: { to: string; label: string; count: number | null }) {
  const { pathname } = useLocation();
  // "Courses" is on for the list and a course's page (/content/courses/…); the others for their pages
  const active =
    to === "/content"
      ? pathname === "/content" || pathname.startsWith("/content/courses/")
      : to === "/content/imports"
        ? pathname === to || pathname.startsWith(`${to}/`) || pathname.startsWith("/content/papers/")
        : pathname === to || pathname.startsWith(`${to}/`);
  return (
    <Link to={to} aria-current={active ? "page" : undefined} className={`tab${active ? " on" : ""}`}>
      {label}
      {count === null ? null : <span className="tab-count">{formatNumber(count)}</span>}
    </Link>
  );
}

export function Content() {
  const courses = useAdminApi(api.courses);
  const runs = useAdminApi(api.importRuns(1, PER_PAGE));
  const ranked = useAdminApi(api.ranked);
  // Refresh reloads the lists, and the open course, run or runs page (they reload when `round` changes)
  const [round, setRound] = useState(0);
  const refresh = () => {
    setRound((n) => n + 1);
    courses.reload();
    runs.reload();
    ranked.reload();
  };

  return (
    <div className="page">
      <header className="page-head page-head-row">
        <div className="stack-6">
          <span className="eyebrow">Courses, papers and imports</span>
          <h1>Courses &amp; papers</h1>
          <p className="muted">
            What the importer brought in from the question bank. Read-only: questions, options and answer keys
            change only through the importer.
          </p>
        </div>
        <div className="row-12">
          <button type="button" className="btn btn-light" onClick={refresh}>
            Refresh
          </button>
        </div>
      </header>

      <nav className="tabs" aria-label="Courses and papers">
        <Tab to="/content" label="Courses" count={courses.result.data?.items.length ?? null} />
        <Tab to="/content/imports" label="Import runs" count={runs.result.data?.total ?? null} />
        <Tab to="/content/ranked" label="Ranked-only" count={ranked.result.data?.items.length ?? null} />
      </nav>

      <Routes>
        <Route index element={<Courses loaded={courses} />} />
        <Route path="courses/:courseId" element={<CourseDetail round={round} />} />
        <Route path="imports" element={<ImportRuns first={runs} round={round} />} />
        <Route path="imports/:runId" element={<RunDetail round={round} onFinished={runs.reload} />} />
        <Route path="papers/:noteCode" element={<PaperHistory round={round} />} />
        <Route path="ranked" element={<Ranked loaded={ranked} />} />
        <Route path="*" element={<NotFound />} />
      </Routes>
    </div>
  );
}
