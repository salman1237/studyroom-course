import { useState } from "react";
import { Link } from "react-router";

import type { AdminCourse, AdminCourseList } from "../../api/client";
import { formatNumber } from "../../lib/format";
import { Badge, type LoadedApi, LoadView } from "./common";

export function courseStatus(course: AdminCourse) {
  if (!course.is_active) return <Badge tone="muted">Switched off</Badge>;
  if (course.papers_live > 0)
    return <Badge tone="ok">{course.is_demo ? "Live · demo course" : "Live"}</Badge>;
  return <Badge tone="warn">No live papers</Badge>;
}

function matches(course: AdminCourse, query: string): boolean {
  const q = query.trim().toLowerCase();
  if (!q) return true;
  return [course.id, course.title.en, course.title.bn].some((text) => text.toLowerCase().includes(q));
}

export function Courses({ loaded }: { loaded: LoadedApi<AdminCourseList> }) {
  const [query, setQuery] = useState("");
  return (
    <LoadView loaded={loaded} what="the courses">
      {(data) => {
        const shown = data.items.filter((c) => matches(c, query));
        return (
          <section className="card stack-14" aria-labelledby="courses-title">
            <div className="card-head">
              <h2 id="courses-title">Courses</h2>
              <label className="search">
                <span className="sr-only">Search courses</span>
                <input
                  type="search"
                  placeholder="Search a course or its id"
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                />
              </label>
            </div>
            {data.items.length === 0 ? (
              <p className="muted">No courses yet: the importer hasn't stored any paper.</p>
            ) : shown.length === 0 ? (
              <p className="muted" role="status">
                No course matches “{query.trim()}”.
              </p>
            ) : (
              <div className="table-scroll">
                <table className="data-table roomy">
                  <thead>
                    <tr>
                      <th scope="col">Course</th>
                      <th scope="col">Id</th>
                      <th scope="col" className="num">
                        Papers live
                      </th>
                      <th scope="col" className="num">
                        Held questions
                      </th>
                      <th scope="col">Status</th>
                    </tr>
                  </thead>
                  <tbody>
                    {shown.map((course) => (
                      <tr key={course.id}>
                        <td>
                          <Link className="row-link" to={`/content/courses/${encodeURIComponent(course.id)}`}>
                            {course.title.en}
                          </Link>
                          <span className="sub" lang="bn">
                            {course.title.bn}
                          </span>
                        </td>
                        <td className="mono">{course.id}</td>
                        <td className="num">
                          {formatNumber(course.papers_live)}
                          {course.papers_hidden > 0 ? (
                            <span className="sub">{formatNumber(course.papers_hidden)} withdrawn</span>
                          ) : null}
                        </td>
                        <td className="num">{formatNumber(course.held_questions)}</td>
                        <td>{courseStatus(course)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </section>
        );
      }}
    </LoadView>
  );
}
