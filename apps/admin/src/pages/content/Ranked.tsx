import type { RankedList } from "../../api/client";
import { formatNumber } from "../../lib/format";
import { Badge, type LoadedApi, LoadView } from "./common";

export function Ranked({ loaded }: { loaded: LoadedApi<RankedList> }) {
  return (
    <LoadView loaded={loaded} what="the ranked list">
      {(data) => (
        <section className="card stack-14" aria-labelledby="ranked-title">
          <h2 id="ranked-title">
            {data.items.length === 0 ? "No ranked-only papers yet" : "Ranked-only papers"}
          </h2>
          <p className="muted">
            The list lives in the repo (<span className="mono">{data.source}</span>, D-060), so every change
            is reviewed like the grading rules. A listed paper, and its twin in the other language, leaves
            practice and keeps its answers on the server until a student hands in. An upload up to{" "}
            {formatNumber(data.grace_hours)} hours after a ranked mock's end still counts as on time.
          </p>
          {data.items.length > 0 ? (
            <div className="table-scroll">
              <table className="data-table roomy">
                <thead>
                  <tr>
                    <th scope="col">Paper</th>
                    <th scope="col">Course</th>
                    <th scope="col">Twin</th>
                    <th scope="col">Status</th>
                  </tr>
                </thead>
                <tbody>
                  {data.items.map((paper) => (
                    <tr key={paper.note_code}>
                      <td className="mono strong">{paper.note_code}</td>
                      <td className="mono">{paper.course_id ?? "–"}</td>
                      <td className="mono">{paper.twin_note_code ?? "–"}</td>
                      <td>
                        {!paper.stored && paper.twin_stored && paper.twin_status === "PUBLISHED" ? (
                          <Badge tone="ok">Taken as its twin</Badge>
                        ) : !paper.stored && paper.twin_stored ? (
                          <Badge tone="muted">Twin withdrawn</Badge>
                        ) : !paper.stored ? (
                          <Badge tone="warn">Not imported yet</Badge>
                        ) : paper.status === "PUBLISHED" ? (
                          <Badge tone="ok">Stored</Badge>
                        ) : (
                          <Badge tone="muted">Withdrawn</Badge>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : null}
        </section>
      )}
    </LoadView>
  );
}
