/** The guide document's form (F086), built from `spec.ts`. Every field is controlled by the document the editor
 * holds; what the admin types is kept as typed (a number as its text) until `cleanDocument` reads it on save. */
import { type ReactNode, useId, useRef } from "react";

import { isObject, type Json, type JsonObject, LABELS, type Spec } from "./spec";

export interface FieldContext {
  /** Editing a stored university: its code can't change (it is the document's key). */
  editing: boolean;
  /** The ids under Sources, shown beside every section's Sources field. */
  sourceIds: string[];
}

type Change = (value: Json | undefined) => void;

function text(value: Json | undefined): string {
  if (typeof value === "string") return value;
  if (typeof value === "number") return String(value);
  return "";
}

function Labelled({
  label,
  hidden,
  children,
  hint,
}: {
  label: string;
  /** The field's name said before the label to screen readers (a pair: "Name, English"). */
  hidden?: string | undefined;
  children: (id: string, name: string | undefined) => ReactNode;
  hint?: string;
}) {
  const id = useId();
  return (
    <div className="g-field">
      {label ? <label htmlFor={id}>{label}</label> : null}
      {children(id, hidden ? `${hidden}, ${label}` : undefined)}
      {hint ? <p className="g-hint">{hint}</p> : null}
    </div>
  );
}

function wide(spec: Spec): boolean {
  return spec.kind === "bi" || spec.kind === "refs";
}

function block(spec: Spec): boolean {
  return spec.kind === "obj" || spec.kind === "list";
}

function Optional({
  spec,
  value,
  onChange,
  ctx,
}: {
  spec: Extract<Spec, { kind: "obj" }>;
  value: Json | undefined;
  onChange: Change;
  ctx: FieldContext;
}) {
  // An unticked section isn't saved; ticking it again brings back what it held.
  const kept = useRef<Json | undefined>(value);
  const on = value !== undefined && value !== null;
  const id = useId();
  return (
    <fieldset className="g-section">
      <legend>
        <label className="g-check" htmlFor={id}>
          <input
            id={id}
            type="checkbox"
            checked={on}
            onChange={(event) => {
              if (event.target.checked) {
                onChange(kept.current ?? {});
              } else {
                kept.current = value;
                onChange(undefined);
              }
            }}
          />
          {spec.label}
        </label>
      </legend>
      {on ? (
        <Fields spec={spec} value={value} onChange={onChange} ctx={ctx} />
      ) : (
        <p className="g-hint">
          Leave unticked when nothing about it is sourced: the app then says it isn't collected yet.
        </p>
      )}
    </fieldset>
  );
}

/** An object's fields: short ones in a grid, then the wide ones, then the sections and lists. */
export function Fields({
  spec,
  value,
  onChange,
  ctx,
}: {
  spec: Extract<Spec, { kind: "obj" }>;
  value: Json | undefined;
  onChange: Change;
  ctx: FieldContext;
}) {
  const current: JsonObject = isObject(value) ? value : {};
  const entries = Object.entries(spec.fields);
  const set = (key: string) => (v: Json | undefined) => {
    // the key is left out when the value is gone (an unknown fact is an absent key)
    const next: JsonObject = Object.fromEntries(Object.entries(current).filter(([k]) => k !== key));
    if (v !== undefined) next[key] = v;
    onChange(next);
  };
  const render = ([key, field]: [string, Spec]) => (
    <Field key={key} spec={field} value={current[key]} onChange={set(key)} ctx={ctx} />
  );
  const short = entries.filter(([, f]) => !block(f) && !wide(f));
  return (
    <div className="stack-14">
      {short.length > 0 ? <div className="g-grid">{short.map(render)}</div> : null}
      {entries.filter(([, f]) => wide(f)).map(render)}
      {entries.filter(([, f]) => block(f)).map(render)}
    </div>
  );
}

export function Field({
  spec,
  value,
  onChange,
  ctx,
}: {
  spec: Spec;
  value: Json | undefined;
  onChange: Change;
  ctx: FieldContext;
}) {
  switch (spec.kind) {
    case "str":
    case "url":
    case "date": {
      const readOnly = spec.kind === "str" && spec.code === true && ctx.editing;
      return (
        <Labelled label={spec.label}>
          {(id) => (
            <input
              id={id}
              type={spec.kind === "str" ? "text" : spec.kind}
              value={text(value)}
              readOnly={readOnly}
              autoComplete="off"
              spellCheck={spec.kind === "str"}
              onChange={(event) => onChange(event.target.value)}
            />
          )}
        </Labelled>
      );
    }
    case "int":
    case "num":
      return (
        <Labelled label={spec.label}>
          {(id) => (
            <input
              id={id}
              type="text"
              inputMode={spec.kind === "int" ? "numeric" : "decimal"}
              value={text(value)}
              autoComplete="off"
              onChange={(event) => onChange(event.target.value)}
            />
          )}
        </Labelled>
      );
    case "sel": {
      const v = typeof value === "string" ? value : "";
      return (
        <Labelled label={spec.label}>
          {(id) => (
            <select id={id} value={v} onChange={(event) => onChange(event.target.value)}>
              {/* a required choice starts on "(choose)", never on the first option */}
              <option value="" disabled={!spec.optional}>
                {spec.optional ? "(not known)" : "(choose)"}
              </option>
              {spec.options.map((o) => (
                <option key={o} value={o}>
                  {LABELS[o] ?? o}
                </option>
              ))}
              {v && !spec.options.includes(v) ? <option value={v}>{v}</option> : null}
            </select>
          )}
        </Labelled>
      );
    }
    case "refs": {
      const shown = Array.isArray(value)
        ? value.filter((s) => typeof s === "string").join(", ")
        : text(value);
      return (
        <Labelled
          label={`${spec.label} (ids, comma-separated)`}
          hint={
            ctx.sourceIds.length > 0
              ? `Sources in this document: ${ctx.sourceIds.join(", ")}`
              : "Add the sources at the bottom first, then name them here."
          }
        >
          {(id) => (
            <input
              id={id}
              type="text"
              value={shown}
              autoComplete="off"
              spellCheck={false}
              onChange={(event) => onChange(event.target.value)}
            />
          )}
        </Labelled>
      );
    }
    case "bi": {
      const pair: JsonObject = isObject(value) ? value : {};
      const set = (lang: "en" | "bn") => (v: string) => onChange({ ...pair, [lang]: v });
      return (
        <div className="g-field">
          {spec.label ? (
            <span className="g-label">
              {spec.label}
              {spec.optional ? " (optional)" : ""}
            </span>
          ) : null}
          <div className="g-pair">
            <Labelled label="English" hidden={spec.label || undefined}>
              {(id, name) => (
                <input
                  id={id}
                  aria-label={name}
                  type="text"
                  lang="en"
                  value={text(pair["en"])}
                  onChange={(event) => set("en")(event.target.value)}
                />
              )}
            </Labelled>
            <Labelled label="বাংলা (Bangla)" hidden={spec.label || undefined}>
              {(id, name) => (
                <input
                  id={id}
                  aria-label={name}
                  type="text"
                  lang="bn"
                  value={text(pair["bn"])}
                  onChange={(event) => set("bn")(event.target.value)}
                />
              )}
            </Labelled>
          </div>
        </div>
      );
    }
    case "obj":
      if (!spec.label) return <Fields spec={spec} value={value} onChange={onChange} ctx={ctx} />;
      if (spec.optional) return <Optional spec={spec} value={value} onChange={onChange} ctx={ctx} />;
      return (
        <fieldset className="g-section">
          <legend>{spec.label}</legend>
          <Fields spec={spec} value={value} onChange={onChange} ctx={ctx} />
        </fieldset>
      );
    case "list": {
      const items: Json[] = Array.isArray(value) ? value : [];
      const setItem = (index: number) => (v: Json | undefined) => {
        const next = [...items];
        next[index] = v === undefined ? {} : v;
        onChange(next);
      };
      return (
        <fieldset className="g-section">
          <legend>{spec.label}</legend>
          {items.length === 0 ? <p className="g-hint">None yet.</p> : null}
          {items.map((item, index) => (
            <div className="g-item" key={index} role="group" aria-label={`${spec.itemLabel} ${index + 1}`}>
              <div className="g-item-head">
                <strong>
                  {spec.itemLabel} {index + 1}
                </strong>
                <button
                  type="button"
                  className="btn btn-light small"
                  aria-label={`Remove ${spec.itemLabel.toLowerCase()} ${index + 1}`}
                  onClick={() => onChange(items.filter((_, i) => i !== index))}
                >
                  Remove
                </button>
              </div>
              <Field spec={spec.item} value={item} onChange={setItem(index)} ctx={ctx} />
            </div>
          ))}
          <div>
            <button
              type="button"
              className="btn btn-light small"
              onClick={() => onChange([...items, spec.item.kind === "bi" ? { en: "", bn: "" } : {}])}
            >
              Add {spec.itemLabel.toLowerCase()}
            </button>
          </div>
        </fieldset>
      );
    }
  }
}
