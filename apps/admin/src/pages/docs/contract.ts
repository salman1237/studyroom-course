/**
 * The committed OpenAPI contract (packages/api-contract/openapi.json), read into what the API docs page shows (F087).
 * The page is built from this file at build time, so it can't drift from the code: `verify.sh contract` regenerates
 * the file from course-service, and a test fails if one of its operations is missing from the page.
 */
import contractText from "../../../../../packages/api-contract/openapi.json?raw";

export type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
export type JsonObject = { [key: string]: Json };

export const METHODS = ["GET", "POST", "PUT", "PATCH", "DELETE"] as const;
export type Method = (typeof METHODS)[number];

/** Who may call an operation. */
export type Access = "public" | "signin" | "anyToken" | "student" | "staff" | "admin";

export const ACCESS_LABELS: Record<Access, string> = {
  public: "None: open to anyone",
  signin: "None: this is a sign-in (a Campus365 email and password in the body)",
  anyToken: "Any Campus365 token: it signs that token out",
  student: "A student's Campus365 token (the app's sign-in)",
  staff: "Guide or report staff: a Campus365 token of an account in GUIDE_ADMIN_UIDS or ADMIN_UIDS",
  admin: "Console admin: a Campus365 token of an account in ADMIN_UIDS",
};

export interface Param {
  name: string;
  in: string;
  required: boolean;
  description: string;
  schema: JsonObject | null;
}

export interface Body {
  required: boolean;
  contentType: string;
  schema: JsonObject | null;
}

export interface Reply {
  status: string;
  description: string;
  contentType: string | null;
  schema: JsonObject | null;
}

export interface Operation {
  /** "GET /api/v1/courses": unique in a contract. */
  key: string;
  method: Method;
  path: string;
  tag: string;
  summary: string;
  description: string;
  access: Access;
  params: Param[];
  body: Body | null;
  responses: Reply[];
}

export interface Group {
  tag: string;
  label: string;
  operations: Operation[];
}

export interface Contract {
  title: string;
  version: string;
  summary: string;
  operations: Operation[];
  groups: Group[];
  schemas: Record<string, JsonObject>;
}

/** Tags in the order the page lists them, with their headings; a tag not named here comes after, A-Z. */
const TAG_ORDER: readonly [string, string][] = [
  ["health", "Health"],
  ["courses", "Courses & papers"],
  ["attempts", "Attempts"],
  ["progress", "Progress"],
  ["corrections", "Corrections"],
  ["ranked", "Ranked mocks"],
  ["reports", "Question reports"],
  ["me", "My account"],
  ["guide", "University guide"],
  ["admin", "Console admin"],
  ["reports admin", "Report staff"],
  ["guide admin", "Guide staff"],
];

export function isObject(value: Json | undefined): value is JsonObject {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function text(value: Json | undefined): string {
  return typeof value === "string" ? value : "";
}

function list(value: Json | undefined): Json[] {
  return Array.isArray(value) ? value : [];
}

/** Whether a call sends `Authorization: Bearer`. */
export function needsToken(access: Access): boolean {
  return access !== "public" && access !== "signin";
}

/** A path value, encoded; `'` too, so a copied curl line in single quotes stays whole. */
export function encodePathValue(value: string): string {
  return encodeURIComponent(value).replace(/'/g, "%27");
}

/** A path value that would change the route (`.` and `..` are resolved away by the browser). */
export function badPathValue(value: string): boolean {
  return value === "." || value === "..";
}

export function operationKey(method: string, path: string): string {
  return `${method} ${path}`;
}

function accessOf(method: Method, path: string, tag: string, secured: boolean): Access {
  // The console's and the guide's own sessions: sign-in takes a password, sign-out takes whatever token it is given.
  if (path.endsWith("/session") && method === "POST" && !secured) return "signin";
  if (path.endsWith("/session") && method === "DELETE") return "anyToken";
  if (!secured) return "public";
  if (path.startsWith("/api/v1/admin/")) return tag === "admin" ? "admin" : "staff";
  return "student";
}

function firstContent(content: Json | undefined): [string, JsonObject | null] | null {
  if (!isObject(content)) return null;
  const type = Object.keys(content)[0];
  if (type === undefined) return null;
  const media = content[type];
  return [type, isObject(media) && isObject(media["schema"]) ? media["schema"] : null];
}

export function parseContract(source: string): Contract {
  const doc: Json = JSON.parse(source) as Json;
  if (!isObject(doc) || !isObject(doc["paths"])) throw new Error("The contract has no paths.");
  const info = isObject(doc["info"]) ? doc["info"] : {};
  const components = isObject(doc["components"]) ? doc["components"] : {};
  const schemas: Record<string, JsonObject> = {};
  if (isObject(components["schemas"])) {
    for (const [name, schema] of Object.entries(components["schemas"])) {
      if (isObject(schema)) schemas[name] = schema;
    }
  }
  const globalSecurity = list(doc["security"]).length > 0;

  const operations: Operation[] = [];
  for (const [path, item] of Object.entries(doc["paths"])) {
    if (!isObject(item)) continue;
    for (const method of METHODS) {
      const op = item[method.toLowerCase()];
      if (!isObject(op)) continue;
      const tag = text(list(op["tags"])[0]) || "other";
      const secured = op["security"] === undefined ? globalSecurity : list(op["security"]).length > 0;
      const params: Param[] = list(op["parameters"])
        .filter(isObject)
        .map((p) => ({
          name: text(p["name"]),
          in: text(p["in"]),
          required: p["required"] === true,
          description: text(p["description"]),
          schema: isObject(p["schema"]) ? p["schema"] : null,
        }));
      const requestBody = isObject(op["requestBody"]) ? op["requestBody"] : null;
      const bodyContent = requestBody ? firstContent(requestBody["content"]) : null;
      const body: Body | null =
        requestBody && bodyContent
          ? {
              required: requestBody["required"] === true,
              contentType: bodyContent[0],
              schema: bodyContent[1],
            }
          : null;
      const responses: Reply[] = Object.entries(isObject(op["responses"]) ? op["responses"] : {})
        .filter((entry): entry is [string, JsonObject] => isObject(entry[1]))
        .map(([status, reply]) => {
          const content = firstContent(reply["content"]);
          return {
            status,
            description: text(reply["description"]),
            contentType: content ? content[0] : null,
            schema: content ? content[1] : null,
          };
        })
        .sort((a, b) => a.status.localeCompare(b.status));
      operations.push({
        key: operationKey(method, path),
        method,
        path,
        tag,
        summary: text(op["summary"]),
        description: text(op["description"]),
        access: accessOf(method, path, tag, secured),
        params,
        body,
        responses,
      });
    }
  }

  const known = new Map(TAG_ORDER);
  const tags = [...new Set(operations.map((o) => o.tag))].sort((a, b) => {
    const ia = TAG_ORDER.findIndex(([t]) => t === a);
    const ib = TAG_ORDER.findIndex(([t]) => t === b);
    if (ia >= 0 || ib >= 0) return (ia < 0 ? Infinity : ia) - (ib < 0 ? Infinity : ib);
    return a.localeCompare(b);
  });
  const groups: Group[] = tags.map((tag) => ({
    tag,
    label: known.get(tag) ?? tag.charAt(0).toUpperCase() + tag.slice(1),
    operations: operations.filter((o) => o.tag === tag),
  }));
  return {
    title: text(info["title"]),
    version: text(info["version"]),
    summary: text(info["summary"]),
    operations: groups.flatMap((g) => g.operations),
    groups,
    schemas,
  };
}

/** The `#/components/schemas/<name>` a schema points to, if it is a reference. */
export function refName(schema: JsonObject): string | null {
  const ref = schema["$ref"];
  const prefix = "#/components/schemas/";
  return typeof ref === "string" && ref.startsWith(prefix) ? ref.slice(prefix.length) : null;
}

/** A schema with its reference followed (once), and the name it was reached by. */
export function resolve(
  schema: JsonObject,
  schemas: Record<string, JsonObject>,
): { name: string | null; schema: JsonObject } {
  const name = refName(schema);
  if (name === null) return { name: null, schema };
  return { name, schema: schemas[name] ?? {} };
}

/** `anyOf: [X, {type: null}]` (Pydantic's `X | None`): X and whether null is allowed. */
export function unwrapNullable(schema: JsonObject): { schema: JsonObject; nullable: boolean } {
  const options = list(schema["anyOf"]).filter(isObject);
  if (options.length === 0) return { schema, nullable: false };
  const rest = options.filter((o) => o["type"] !== "null");
  if (rest.length === 1 && rest.length < options.length) {
    const only = rest[0] ?? {};
    const merged: JsonObject = { ...only };
    for (const key of ["description", "default", "title"]) {
      const value = schema[key];
      if (value !== undefined && merged[key] === undefined) merged[key] = value;
    }
    return { schema: merged, nullable: true };
  }
  return { schema, nullable: false };
}

/** A short type, like "string", "integer", "array of CourseItem", "Bi or null", "one of: open, done". */
export function typeOf(schema: JsonObject | null, schemas: Record<string, JsonObject>): string {
  if (schema === null) return "any";
  const { schema: inner, nullable } = unwrapNullable(schema);
  const suffix = nullable ? " or null" : "";
  const name = refName(inner);
  if (name !== null) return name + suffix;
  const enumValues = list(inner["enum"]);
  if (enumValues.length > 0) return `one of: ${enumValues.map((v) => String(v)).join(", ")}${suffix}`;
  if (inner["const"] !== undefined) return `exactly ${JSON.stringify(inner["const"])}${suffix}`;
  const options = [...list(inner["anyOf"]), ...list(inner["oneOf"])].filter(isObject);
  if (options.length > 0) return options.map((o) => typeOf(o, schemas)).join(" or ") + suffix;
  const all = list(inner["allOf"]).filter(isObject);
  if (all.length === 1 && all[0]) return typeOf(all[0], schemas) + suffix;
  const type = text(inner["type"]);
  if (type === "array") {
    const items = isObject(inner["items"]) ? inner["items"] : null;
    return `array of ${typeOf(items, schemas)}${suffix}`;
  }
  if (type === "object" && !isObject(inner["properties"]) && isObject(inner["additionalProperties"])) {
    return `map of ${typeOf(inner["additionalProperties"], schemas)}${suffix}`;
  }
  const format = text(inner["format"]);
  return (type || "any") + (format ? ` (${format})` : "") + suffix;
}

/** The limits a schema sets, in words: pattern, lengths, ranges, item counts, default. */
export function limitsOf(schema: JsonObject | null): string[] {
  if (schema === null) return [];
  const { schema: inner } = unwrapNullable(schema);
  const out: string[] = [];
  const num = (key: string) => (typeof inner[key] === "number" ? (inner[key] as number) : null);
  const minLength = num("minLength");
  const maxLength = num("maxLength");
  if (minLength !== null && maxLength !== null) out.push(`${minLength}-${maxLength} characters`);
  else if (minLength !== null) out.push(`at least ${minLength} characters`);
  else if (maxLength !== null) out.push(`at most ${maxLength} characters`);
  const minimum = num("minimum");
  const maximum = num("maximum");
  if (minimum !== null && maximum !== null) out.push(`${minimum} to ${maximum}`);
  else if (minimum !== null) out.push(`at least ${minimum}`);
  else if (maximum !== null) out.push(`at most ${maximum}`);
  const exclusiveMinimum = num("exclusiveMinimum");
  if (exclusiveMinimum !== null) out.push(`more than ${exclusiveMinimum}`);
  const minItems = num("minItems");
  const maxItems = num("maxItems");
  if (minItems !== null) out.push(`at least ${minItems} items`);
  if (maxItems !== null) out.push(`at most ${maxItems} items`);
  if (typeof inner["pattern"] === "string") out.push(`matches ${inner["pattern"]}`);
  const fallback = schema["default"] ?? inner["default"];
  if (fallback !== undefined) out.push(`default ${JSON.stringify(fallback)}`);
  return out;
}

/** The properties of an object schema (following one reference), with whether each is required. */
export function propertiesOf(
  schema: JsonObject | null,
  schemas: Record<string, JsonObject>,
): { name: string; required: boolean; schema: JsonObject }[] | null {
  if (schema === null) return null;
  const { schema: target } = resolve(unwrapNullable(schema).schema, schemas);
  const properties = target["properties"];
  if (!isObject(properties)) return null;
  const required = new Set(list(target["required"]).map(text));
  return Object.entries(properties)
    .filter((entry): entry is [string, JsonObject] => isObject(entry[1]))
    .map(([name, property]) => ({ name, required: required.has(name), schema: property }));
}

/** The object schema an array or reference ends at, for listing its fields (arrays of objects too). */
export function shapeOf(schema: JsonObject | null, schemas: Record<string, JsonObject>): JsonObject | null {
  if (schema === null) return null;
  const { schema: inner } = unwrapNullable(schema);
  if (text(inner["type"]) === "array" && isObject(inner["items"])) return shapeOf(inner["items"], schemas);
  const all = list(inner["allOf"]).filter(isObject);
  if (all.length === 1 && all[0]) return shapeOf(all[0], schemas);
  const { schema: target } = resolve(inner, schemas);
  return isObject(target["properties"]) ? target : null;
}

/** "{name}" path parameters, in order. */
export function pathNames(path: string): string[] {
  return [...path.matchAll(/\{([^}]+)\}/g)].map((m) => m[1] ?? "");
}

/** The path with its parameters filled in (encoded) and the query string of the non-empty values. */
export function buildUrl(op: Operation, values: Record<string, string>): string {
  const path = op.path.replace(/\{([^}]+)\}/g, (_, name: string) =>
    encodePathValue(values[name]?.trim() ?? ""),
  );
  const query = new URLSearchParams();
  for (const param of op.params) {
    const value = values[param.name]?.trim();
    if (param.in === "query" && value) query.set(param.name, value);
  }
  const search = query.toString();
  return search ? `${path}?${search}` : path;
}

/** Whether the docs page may send this request with the signed-in admin's session (reads only, D-070). */
export function canTry(op: Operation): boolean {
  return op.method === "GET" && (op.access === "public" || op.access === "admin" || op.access === "staff");
}

export const CONTRACT = parseContract(contractText);
