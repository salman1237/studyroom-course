import { Fragment } from "react";

import {
  type JsonObject,
  type Method,
  limitsOf,
  propertiesOf,
  shapeOf,
  typeOf,
  unwrapNullable,
} from "./contract";

export function MethodBadge({ method }: { method: Method }) {
  return <span className={`method method-${method.toLowerCase()}`}>{method}</span>;
}

/** A path that may wrap only after a "/" (never inside a name). */
export function PathText({ path }: { path: string }) {
  const parts = path.split("/");
  return (
    <>
      {parts.map((part, i) => (
        <Fragment key={i}>
          {part}
          {i < parts.length - 1 ? (
            <>
              /<wbr />
            </>
          ) : null}
        </Fragment>
      ))}
    </>
  );
}

/** A contract description as text: blank lines make paragraphs, `backticks` make code. Never parsed as HTML. */
export function Prose({ text }: { text: string }) {
  const paragraphs = text
    .split(/\n\s*\n/)
    .map((p) => p.replace(/\s*\n\s*/g, " ").trim())
    .filter(Boolean);
  if (paragraphs.length === 0) return null;
  return (
    <>
      {paragraphs.map((paragraph, i) => (
        <p key={i} className="docs-prose">
          {paragraph
            .split("`")
            .map((part, j) =>
              j % 2 === 1 ? <code key={j}>{part}</code> : <Fragment key={j}>{part}</Fragment>,
            )}
        </p>
      ))}
    </>
  );
}

export function Notes({ schema, description }: { schema: JsonObject; description?: string }) {
  const { schema: inner } = unwrapNullable(schema);
  const said = description || (typeof inner["description"] === "string" ? inner["description"] : "");
  const limits = limitsOf(schema);
  return (
    <>
      {said ? <Prose text={said} /> : null}
      {limits.length > 0 ? <p className="docs-limits">{limits.join(" · ")}</p> : null}
    </>
  );
}

const MAX_DEPTH = 6;

/** The fields of an object schema as a table; a field that is itself an object opens its own fields. */
export function SchemaFields({
  schema,
  schemas,
  seen = [],
}: {
  schema: JsonObject | null;
  schemas: Record<string, JsonObject>;
  seen?: readonly string[];
}) {
  const shape = shapeOf(schema, schemas);
  const fields = shape ? propertiesOf(shape, schemas) : null;
  if (!fields || fields.length === 0) {
    return <p className="docs-limits">Type: {typeOf(schema, schemas)}</p>;
  }
  return (
    <div className="table-scroll">
      <table className="data-table docs-fields">
        <thead>
          <tr>
            <th scope="col">Field</th>
            <th scope="col">Type</th>
            <th scope="col">Notes</th>
          </tr>
        </thead>
        <tbody>
          {fields.map((field) => {
            const nested = shapeOf(field.schema, schemas);
            const nestedName = nested && typeof nested["title"] === "string" ? nested["title"] : field.name;
            const open = nested !== null && !seen.includes(nestedName) && seen.length < MAX_DEPTH;
            return (
              <tr key={field.name}>
                <th scope="row">
                  <code>{field.name}</code>
                  {field.required ? <span className="docs-req">required</span> : null}
                </th>
                <td className="docs-type">{typeOf(field.schema, schemas)}</td>
                <td>
                  <Notes schema={field.schema} />
                  {open ? (
                    <details className="docs-nested">
                      <summary>Fields of {nestedName}</summary>
                      <SchemaFields schema={nested} schemas={schemas} seen={[...seen, nestedName]} />
                    </details>
                  ) : null}
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}
