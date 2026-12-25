import contractUrl from "../../../../packages/api-contract/openapi.json?url";
import { useEffect, useRef } from "react";
import { Link, useSearchParams } from "react-router";

import { useAuth } from "../auth/AuthContext";
import { counted } from "../lib/format";
import {
  ACCESS_LABELS,
  CONTRACT,
  type Contract,
  type Group,
  type Operation,
  type Reply,
  refName,
  typeOf,
} from "./docs/contract";
import { MethodBadge, Notes, PathText, Prose, SchemaFields } from "./docs/parts";
import { PUBLIC_BASE, TryIt } from "./docs/TryIt";

const STATUS_MEANING: Record<string, string> = {
  "200": "OK",
  "201": "Created",
  "204": "Done, no body",
  "304": "Not modified: the copy you have is current",
  "400": "Bad request",
  "401": "No token, or Campus365 rejected it",
  "403": "Signed in, but not allowed here",
  "404": "Not found",
  "409": "Conflict with what is stored",
  "422": "The request didn't validate",
  "503": "The database or Campus365 didn't answer: try again",
};

function matches(op: Operation, query: string): boolean {
  if (!query) return true;
  const haystack = `${op.method} ${op.path} ${op.summary} ${op.tag}`.toLowerCase();
  return query
    .toLowerCase()
    .split(/\s+/)
    .filter(Boolean)
    .every((word) => haystack.includes(word));
}

function ReplyBody({ reply, contract }: { reply: Reply; contract: Contract }) {
  if (reply.schema === null) return <span className="muted">No body</span>;
  const name = refName(reply.schema);
  if (name === "ErrorEnvelope") {
    return (
      <span>
        Error envelope <code>{"{error: {code, message, details}}"}</code>
      </span>
    );
  }
  return (
    <>
      <span className="docs-type">{typeOf(reply.schema, contract.schemas)}</span>
      <details className="docs-nested">
        <summary>Fields of the {reply.status} body</summary>
        <SchemaFields schema={reply.schema} schemas={contract.schemas} />
      </details>
    </>
  );
}

function OperationView({ op, group, contract }: { op: Operation; group: Group; contract: Contract }) {
  return (
    <article className="card docs-op" aria-labelledby="op-title">
      <div className="docs-op-head">
        <MethodBadge method={op.method} />
        <h2 id="op-title" className="mono" tabIndex={-1}>
          <PathText path={op.path} />
        </h2>
      </div>
      {op.summary ? <p className="docs-summary">{op.summary}</p> : null}
      <Prose text={op.description} />
      <dl className="docs-facts">
        <div>
          <dt>Auth</dt>
          <dd>{ACCESS_LABELS[op.access]}</dd>
        </div>
        <div>
          <dt>Group</dt>
          <dd>{group.label}</dd>
        </div>
      </dl>

      <h3>Parameters</h3>
      {op.params.length === 0 ? (
        <p className="muted">None.</p>
      ) : (
        <div className="table-scroll">
          <table className="data-table docs-fields">
            <caption className="sr-only">Parameters</caption>
            <thead>
              <tr>
                <th scope="col">Name</th>
                <th scope="col">In</th>
                <th scope="col">Type</th>
                <th scope="col">Notes</th>
              </tr>
            </thead>
            <tbody>
              {op.params.map((param) => (
                <tr key={`${param.in}-${param.name}`}>
                  <th scope="row">
                    <code>{param.name}</code>
                    {param.required ? <span className="docs-req">required</span> : null}
                  </th>
                  <td>{param.in}</td>
                  <td className="docs-type">{typeOf(param.schema, contract.schemas)}</td>
                  <td>
                    {param.schema ? (
                      <Notes schema={param.schema} description={param.description} />
                    ) : (
                      <Prose text={param.description} />
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      <h3>Request body</h3>
      {op.body === null ? (
        <p className="muted">None.</p>
      ) : (
        <>
          <p className="docs-limits">
            <code>{op.body.contentType}</code>, {op.body.required ? "required" : "optional"}:{" "}
            {typeOf(op.body.schema, contract.schemas)}
          </p>
          <SchemaFields schema={op.body.schema} schemas={contract.schemas} />
        </>
      )}

      <h3>Responses</h3>
      <div className="table-scroll">
        <table className="data-table docs-fields">
          <caption className="sr-only">Responses</caption>
          <thead>
            <tr>
              <th scope="col">Status</th>
              <th scope="col">Meaning</th>
              <th scope="col">Body</th>
            </tr>
          </thead>
          <tbody>
            {op.responses.map((reply) => (
              <tr key={reply.status}>
                <th scope="row">
                  <span className={`docs-status ${reply.status < "400" ? "ok" : "bad"}`}>{reply.status}</span>
                </th>
                <td>{STATUS_MEANING[reply.status] ?? reply.description}</td>
                <td>
                  <ReplyBody reply={reply} contract={contract} />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </article>
  );
}

/** The API docs (F087): every operation of the committed contract, grouped, with a reads-only try-it (D-070). */
export function ApiDocs({ contract = CONTRACT }: { contract?: Contract }) {
  const { state } = useAuth();
  const token = state.status === "signedIn" ? state.token : null;
  const [params, setParams] = useSearchParams();
  const query = params.get("q") ?? "";
  const groups = contract.groups
    .map((group) => ({ ...group, operations: group.operations.filter((op) => matches(op, query)) }))
    .filter((group) => group.operations.length > 0);
  const wanted = params.get("op");
  const selected =
    contract.operations.find((op) => op.key === wanted) ?? groups[0]?.operations[0] ?? contract.operations[0];
  const selectedGroup = contract.groups.find((group) => group.tag === selected?.tag);

  // An operation picked from the list takes focus (on a narrow screen the list sits above it, so it would change
  // unseen). Not when a search changes which one is shown first: focus stays in the search box.
  const picked = useRef(false);
  const selectedKey = selected?.key;
  useEffect(() => {
    if (!picked.current) return;
    picked.current = false;
    const title = document.getElementById("op-title");
    title?.focus();
    title?.scrollIntoView?.({ block: "start" });
  }, [selectedKey]);

  function linkTo(op: Operation) {
    const next = new URLSearchParams();
    if (query) next.set("q", query);
    next.set("op", op.key);
    return { search: `?${next.toString()}` };
  }

  return (
    <div className="page rise docs">
      <header className="page-head page-head-row">
        <div>
          <h1>API docs</h1>
          <p className="muted">
            {contract.title} {contract.version}. Built from the OpenAPI contract the app is built against (
            <code>packages/api-contract/openapi.json</code>), so it can't drift from the code. Base URL{" "}
            <code>{PUBLIC_BASE}</code>; {counted(contract.operations.length, "operation")}.
          </p>
        </div>
        <a className="btn btn-light small" href={contractUrl} download="openapi.json">
          Download openapi.json
        </a>
      </header>
      <div className="docs-layout">
        <nav className="card docs-nav" aria-label="Endpoints">
          <div className="search">
            <label htmlFor="docs-search" className="sr-only">
              Search endpoints
            </label>
            <input
              id="docs-search"
              type="search"
              placeholder="Search endpoints"
              value={query}
              onChange={(event) => {
                const next = new URLSearchParams(params);
                if (event.target.value) next.set("q", event.target.value);
                else next.delete("q");
                setParams(next, { replace: true });
              }}
            />
          </div>
          {groups.length === 0 ? <p className="muted">No endpoint matches “{query}”.</p> : null}
          {groups.map((group) => (
            <section key={group.tag} aria-labelledby={`group-${group.tag.replace(/\s+/g, "-")}`}>
              <h2 className="docs-group" id={`group-${group.tag.replace(/\s+/g, "-")}`}>
                {group.label}
              </h2>
              <ul>
                {group.operations.map((op) => (
                  <li key={op.key}>
                    <Link
                      to={linkTo(op)}
                      className="docs-ep"
                      onClick={() => {
                        picked.current = true;
                      }}
                      aria-current={op.key === selected?.key ? "true" : undefined}
                    >
                      <MethodBadge method={op.method} />{" "}
                      <span className="mono">
                        <PathText path={op.path} />
                      </span>
                    </Link>
                  </li>
                ))}
              </ul>
            </section>
          ))}
        </nav>
        {selected && selectedGroup ? (
          <div className="docs-main">
            <OperationView op={selected} group={selectedGroup} contract={contract} />
            <TryIt key={selected.key} op={selected} token={token} />
          </div>
        ) : null}
      </div>
    </div>
  );
}
