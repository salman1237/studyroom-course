import { useEffect, useRef, useState } from "react";
import { Link } from "react-router";

import {
  type Operation,
  badPathValue,
  buildUrl,
  canTry,
  encodePathValue,
  isObject,
  needsToken,
  pathNames,
  unwrapNullable,
} from "./contract";

/** The deployed course-service, for the curl line. The page itself calls its own origin (nginx forwards /api/). */
export const PUBLIC_BASE = "https://api-studyroom.salmandev.io";

/** How much of an answer the page shows (the whole guide is far longer). */
export const SHOWN_LIMIT = 20000;

interface Result {
  status: number;
  statusText: string;
  body: string;
}

function curlFor(op: Operation, values: Record<string, string>): string {
  const path = op.path.replace(/\{([^}]+)\}/g, (whole, name: string) => {
    const value = values[name]?.trim();
    return value ? encodePathValue(value) : whole;
  });
  const query = new URLSearchParams();
  for (const param of op.params) {
    const value = values[param.name]?.trim();
    if (param.in === "query" && value) query.set(param.name, value);
  }
  const search = query.toString();
  const url = `${PUBLIC_BASE}${path}${search ? `?${search}` : ""}`;
  const lines = [op.method === "GET" ? `curl '${url}'` : `curl -X ${op.method} '${url}'`];
  if (needsToken(op.access)) lines.push(`-H "Authorization: Bearer $TOKEN"`);
  if (op.body) lines.push(`-H "Content-Type: ${op.body.contentType}"`, "-d @body.json");
  return lines.join(" \\\n  ");
}

function shown(raw: string): string {
  let body = raw;
  try {
    body = JSON.stringify(JSON.parse(raw), null, 2);
  } catch {
    // Not JSON: shown as it came.
  }
  if (body.length <= SHOWN_LIMIT) return body;
  return `${body.slice(0, SHOWN_LIMIT)}\n… ${(body.length - SHOWN_LIMIT).toLocaleString("en")} more characters not shown`;
}

function whyNot(op: Operation): string {
  if (op.method !== "GET") {
    return `This page only sends reads (GET), so it can never change or delete data. Use the console's own section for this, or curl with a token.`;
  }
  return "This needs a student's own token (the app's sign-in). The page doesn't send your admin session as a student.";
}

/** Send the operation from the page: reads only, public ones without a token, admin ones with the session (D-070). */
export function TryIt({ op, token }: { op: Operation; token: string | null }) {
  const inputs = op.params.filter((p) => p.in === "path" || p.in === "query");
  const [values, setValues] = useState<Record<string, string>>({});
  const [running, setRunning] = useState(false);
  const [result, setResult] = useState<Result | null>(null);
  const [failure, setFailure] = useState<string | null>(null);
  const abort = useRef<AbortController | null>(null);
  useEffect(() => () => abort.current?.abort(), []);

  const tryable = canTry(op);
  const needsSession = needsToken(op.access);
  const ready = tryable && (!needsSession || token !== null);
  const missing = pathNames(op.path).filter((name) => !values[name]?.trim());
  const refused = pathNames(op.path).filter((name) => badPathValue(values[name]?.trim() ?? ""));

  async function run() {
    abort.current?.abort();
    const controller = new AbortController();
    abort.current = controller;
    setRunning(true);
    setFailure(null);
    setResult(null);
    const headers: Record<string, string> = { Accept: "application/json" };
    if (needsSession && token) headers["Authorization"] = `Bearer ${token}`;
    try {
      const response = await fetch(buildUrl(op, values), {
        method: "GET",
        headers,
        credentials: "omit",
        cache: "no-store",
        signal: controller.signal,
      });
      const raw = await response.text();
      if (controller.signal.aborted) return;
      setResult({ status: response.status, statusText: response.statusText, body: shown(raw) });
    } catch (cause) {
      if (cause instanceof DOMException && cause.name === "AbortError") return;
      setFailure("Can't reach course-service. Check your connection and try again.");
    } finally {
      if (!controller.signal.aborted) setRunning(false);
    }
  }

  return (
    <section className="card docs-try" aria-labelledby="try-title">
      <h3 id="try-title">Try it</h3>
      {!tryable ? (
        <p className="muted">{whyNot(op)}</p>
      ) : !ready ? (
        <p className="muted">
          <Link to="/">Sign in to the console</Link> to try this with your admin session.
        </p>
      ) : (
        <form
          className="docs-try-form"
          onSubmit={(event) => {
            event.preventDefault();
            void run();
          }}
        >
          {inputs.map((param) => {
            const id = `try-${param.in}-${param.name}`;
            const { schema } = param.schema ? unwrapNullable(param.schema) : { schema: null };
            const options = schema && Array.isArray(schema["enum"]) ? schema["enum"] : null;
            const label = `${param.name}${param.in === "path" ? " (path, required)" : param.required ? " (required)" : ""}`;
            return (
              <div className="docs-try-field" key={id}>
                <label htmlFor={id}>{label}</label>
                {options ? (
                  <select
                    id={id}
                    value={values[param.name] ?? ""}
                    onChange={(e) => setValues({ ...values, [param.name]: e.target.value })}
                  >
                    <option value="">(not sent)</option>
                    {options.map((option) => (
                      <option key={String(option)} value={String(option)}>
                        {String(option)}
                      </option>
                    ))}
                  </select>
                ) : (
                  <input
                    id={id}
                    value={values[param.name] ?? ""}
                    placeholder={
                      schema && isObject(schema) && schema["default"] !== undefined
                        ? `default ${String(schema["default"])}`
                        : ""
                    }
                    onChange={(e) => setValues({ ...values, [param.name]: e.target.value })}
                    autoComplete="off"
                    spellCheck={false}
                  />
                )}
              </div>
            );
          })}
          <div className="docs-try-run">
            <button
              className="btn btn-primary"
              type="submit"
              disabled={running || missing.length > 0 || refused.length > 0}
            >
              {running ? "Sending…" : `Send GET`}
            </button>
            {missing.length > 0 ? <span className="muted">Fill in {missing.join(", ")} first.</span> : null}
            {refused.length > 0 ? (
              <span className="muted">
                {refused.join(", ")} can't be &quot;.&quot; or &quot;..&quot;: it would change the route.
              </span>
            ) : null}
          </div>
          {needsSession ? (
            <p className="docs-limits">
              Sent with the session you signed in with. The page never shows or stores the token.
            </p>
          ) : (
            <p className="docs-limits">Public: sent without a token.</p>
          )}
        </form>
      )}
      <div role="region" aria-label="curl">
        <pre className="docs-code">{curlFor(op, values)}</pre>
      </div>
      {failure ? (
        <p className="docs-problem" role="alert">
          {failure}
        </p>
      ) : null}
      {/* Always present, so a screen reader announces the answer when it arrives. */}
      <div className="docs-result" role="status">
        {result ? (
          <p>
            <span className={`docs-status ${result.status < 400 ? "ok" : "bad"}`}>{result.status}</span>{" "}
            {result.statusText}
            {result.status === 401 && needsSession
              ? " Your session has ended: sign in to the console again."
              : ""}
          </p>
        ) : null}
      </div>
      {result ? (
        <div role="region" aria-label="Response body">
          <pre className="docs-code">{result.body}</pre>
        </div>
      ) : null}
    </section>
  );
}
