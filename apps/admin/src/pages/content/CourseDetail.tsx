import { Link, useParams } from "react-router";

import { api, type AdminPaper, type AdminRelease } from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { formatDateTime, formatNumber } from "../../lib/format";
import { Badge, LoadView } from "./common";
import { paperPath } from "./ImportLog";
import { courseStatus } from "./Courses";

function paperStatus(paper: AdminPaper) {
  if (paper.visible) return <Badge tone="ok">Live</Badge>;
  if (paper.status !== "PUBLISHED") return <Badge tone="warn">Withdrawn</Badge>;
  return <Badge tone="muted">Hidden</Badge>;
}

function heldList(release: AdminRelease): string {
  if (release.held_nums.length === 0) return "none";
  return release.held_nums.map((n) => `Q${n}`).join(", ");
}

function ReleaseLine({ release }: { release: AdminRelease }) {
  return (
    <>
      <span className="mono">{release.release}</span>
      <span className="sub">
        imported {formatDateTime(release.imported_at)} · {formatNumber(release.total_questions)} questions ·{" "}
        {formatNumber(release.duration_min)} min · −{release.negative_marking} per wrong
      </span>
    </>
  );
}

function Paper({ paper }: { paper: AdminPaper }) {
  const current = paper.releases.find((r) => r.current) ?? null;
  const earlier = paper.releases.filter((r) => !r.current);
  return (
    <tr>
      <td>
        <span className="mono strong">{paper.note_code}</span>
        <span className="sub">
          {paper.academic_year}
          {paper.set_label ? ` · ${paper.set_label}` : ""}
          {paper.twin_note_code ? ` · twin ${paper.twin_note_code}` : ""}
          {" · "}
          <Link
            to={paperPath(paper.note_code)}
            className="text-link"
            aria-label={`Import history of ${paper.note_code}`}
          >
            Import history
          </Link>
        </span>
      </td>
      <td>
        {current ? <ReleaseLine release={current} /> : <span className="muted">no current release</span>}
        {earlier.length > 0 ? (
          <details className="earlier">
            <summary>
              {earlier.length === 1
                ? "1 earlier release"
                : `${formatNumber(earlier.length)} earlier releases`}
            </summary>
            <ul>
              {earlier.map((r) => (
                <li key={r.release}>
                  <ReleaseLine release={r} />
                  <span className="sub">
                    held: {heldList(r)} · bonus: {formatNumber(r.bonus)}
                  </span>
                </li>
              ))}
            </ul>
          </details>
        ) : null}
      </td>
      <td>{current ? heldList(current) : "–"}</td>
      <td className="num">{current ? formatNumber(current.bonus) : "–"}</td>
      <td>
        <span className="badges">
          {paperStatus(paper)}
          {paper.ranked ? <Badge tone="indigo">Ranked-only</Badge> : null}
        </span>
      </td>
    </tr>
  );
}

function Detail({ courseId, round }: { courseId: string; round: number }) {
  const loaded = useAdminApi(api.course(courseId), round);
  return (
    <LoadView loaded={loaded} what="the course">
      {({ course, papers }) => (
        <section className="card stack-14" aria-labelledby="course-title">
          <div className="card-head">
            <div className="stack-6">
              <h2 id="course-title">{course.title.en}</h2>
              <span className="muted" lang="bn">
                {course.title.bn}
              </span>
            </div>
            <span className="badges">
              <span className="mono">{course.id}</span>
              {courseStatus(course)}
            </span>
          </div>
          {papers.length === 0 ? (
            <p className="muted">No papers stored for this course.</p>
          ) : (
            <div className="table-scroll">
              <table className="data-table roomy">
                <thead>
                  <tr>
                    <th scope="col">Paper</th>
                    <th scope="col">Current release</th>
                    <th scope="col">Held (never scored)</th>
                    <th scope="col" className="num">
                      Bonus
                    </th>
                    <th scope="col">Status</th>
                  </tr>
                </thead>
                <tbody>
                  {papers.map((paper) => (
                    <Paper key={paper.note_code} paper={paper} />
                  ))}
                </tbody>
              </table>
            </div>
          )}
          <p className="muted note-small">
            A correction from the question bank arrives as a new release; earlier releases stay, so past
            attempts keep the paper they were graded on.
          </p>
        </section>
      )}
    </LoadView>
  );
}

export function CourseDetail({ round }: { round: number }) {
  const { courseId = "" } = useParams();
  return (
    <div className="stack-14">
      <Link to="/content" className="text-link">
        ← All courses
      </Link>
      <Detail key={courseId} courseId={courseId} round={round} />
    </div>
  );
}
