import {
  type JsonObject,
  badPathValue,
  buildUrl,
  canTry,
  limitsOf,
  parseContract,
  pathNames,
  propertiesOf,
  shapeOf,
  typeOf,
} from "./contract";

const SCHEMAS: Record<string, JsonObject> = {
  Bi: {
    title: "Bi",
    type: "object",
    properties: { en: { type: "string" }, bn: { type: "string" } },
    required: ["en", "bn"],
  },
  Course: {
    title: "Course",
    type: "object",
    properties: {
      id: { type: "string", pattern: "^[A-Z]+$" },
      title: { $ref: "#/components/schemas/Bi" },
      subtitle: { anyOf: [{ $ref: "#/components/schemas/Bi" }, { type: "null" }] },
    },
    required: ["id", "title"],
  },
};

function contract(paths: JsonObject, security?: JsonObject[]) {
  return parseContract(
    JSON.stringify({
      openapi: "3.1.0",
      info: { title: "course-service", version: "0.1.0" },
      paths,
      components: { schemas: SCHEMAS },
      ...(security ? { security } : {}),
    }),
  );
}

const BEARER = [{ HTTPBearer: [] }];

describe("reading the contract", () => {
  it("groups operations by tag in the page's order, methods in order within a path", () => {
    const c = contract({
      "/api/v1/admin/me": { get: { tags: ["admin"], security: BEARER, responses: {} } },
      "/api/v1/zzz": { get: { tags: ["zzz new"], responses: {} } },
      "/api/v1/health": { get: { tags: ["health"], responses: {} } },
      "/api/v1/me": {
        delete: { tags: ["me"], security: BEARER, responses: {} },
        get: { tags: ["me"], security: BEARER, responses: {} },
      },
    });
    expect(c.groups.map((g) => g.label)).toEqual(["Health", "My account", "Console admin", "Zzz new"]);
    expect(c.operations.map((o) => o.key)).toEqual([
      "GET /api/v1/health",
      "GET /api/v1/me",
      "DELETE /api/v1/me",
      "GET /api/v1/admin/me",
      "GET /api/v1/zzz",
    ]);
  });

  it("says who may call each operation from its security and path", () => {
    const c = contract({
      "/api/v1/health": { get: { tags: ["health"], responses: {} } },
      "/api/v1/me": { get: { tags: ["me"], security: BEARER, responses: {} } },
      "/api/v1/admin/me": { get: { tags: ["admin"], security: BEARER, responses: {} } },
      "/api/v1/admin/reports": { get: { tags: ["reports admin"], security: BEARER, responses: {} } },
      "/api/v1/admin/session": {
        post: { tags: ["admin"], responses: {} },
        delete: { tags: ["admin"], security: BEARER, responses: {} },
      },
      "/api/v1/admin/guide/session": { delete: { tags: ["guide admin"], security: BEARER, responses: {} } },
    });
    const access = Object.fromEntries(c.operations.map((o) => [o.key, o.access]));
    expect(access).toEqual({
      "GET /api/v1/health": "public",
      "GET /api/v1/me": "student",
      "GET /api/v1/admin/me": "admin",
      "GET /api/v1/admin/reports": "staff",
      "POST /api/v1/admin/session": "signin",
      "DELETE /api/v1/admin/session": "anyToken",
      "DELETE /api/v1/admin/guide/session": "anyToken",
    });
  });

  it("a contract-wide security applies unless an operation clears it", () => {
    const c = contract(
      {
        "/api/v1/me": { get: { tags: ["me"], responses: {} } },
        "/api/v1/health": { get: { tags: ["health"], security: [], responses: {} } },
      },
      BEARER,
    );
    expect(c.operations.map((o) => [o.key, o.access])).toEqual([
      ["GET /api/v1/health", "public"],
      ["GET /api/v1/me", "student"],
    ]);
  });

  it("keeps parameters, the body and every response with its schema", () => {
    const c = contract({
      "/api/v1/courses/{course_id}": {
        put: {
          tags: ["courses"],
          security: BEARER,
          parameters: [{ in: "path", name: "course_id", required: true, schema: { type: "string" } }],
          requestBody: {
            required: true,
            content: { "application/json": { schema: { $ref: "#/components/schemas/Course" } } },
          },
          responses: {
            "422": { description: "Unprocessable Entity" },
            "200": {
              description: "OK",
              content: { "application/json": { schema: { $ref: "#/components/schemas/Course" } } },
            },
          },
        },
      },
    });
    const op = c.operations[0];
    expect(op?.params).toEqual([
      { name: "course_id", in: "path", required: true, description: "", schema: { type: "string" } },
    ]);
    expect(op?.body).toEqual({
      required: true,
      contentType: "application/json",
      schema: { $ref: "#/components/schemas/Course" },
    });
    expect(op?.responses.map((r) => [r.status, r.schema !== null])).toEqual([
      ["200", true],
      ["422", false],
    ]);
  });

  it("refuses a file without paths", () => {
    expect(() => parseContract("{}")).toThrow("The contract has no paths.");
  });
});

describe("describing schemas", () => {
  it("names types the way Pydantic writes them", () => {
    expect(typeOf({ $ref: "#/components/schemas/Bi" }, SCHEMAS)).toBe("Bi");
    expect(typeOf({ anyOf: [{ $ref: "#/components/schemas/Bi" }, { type: "null" }] }, SCHEMAS)).toBe(
      "Bi or null",
    );
    expect(typeOf({ type: "array", items: { $ref: "#/components/schemas/Course" } }, SCHEMAS)).toBe(
      "array of Course",
    );
    expect(typeOf({ enum: ["open", "done", "all"], type: "string" }, SCHEMAS)).toBe(
      "one of: open, done, all",
    );
    expect(typeOf({ type: "string", format: "date-time" }, SCHEMAS)).toBe("string (date-time)");
    expect(typeOf({ type: "object", additionalProperties: { type: "integer" } }, SCHEMAS)).toBe(
      "map of integer",
    );
    expect(typeOf({ anyOf: [{ type: "string" }, { type: "integer" }] }, SCHEMAS)).toBe("string or integer");
    expect(typeOf(null, SCHEMAS)).toBe("any");
  });

  it("puts limits in words", () => {
    expect(limitsOf({ type: "integer", minimum: 1, maximum: 100, default: 20 })).toEqual([
      "1 to 100",
      "default 20",
    ]);
    expect(limitsOf({ anyOf: [{ type: "string", maxLength: 80 }, { type: "null" }] })).toEqual([
      "at most 80 characters",
    ]);
    expect(limitsOf({ type: "string", pattern: "^[A-Z]+$", minLength: 2 })).toEqual([
      "at least 2 characters",
      "matches ^[A-Z]+$",
    ]);
  });

  it("lists an object's fields with which are required, through references and arrays", () => {
    expect(
      propertiesOf({ $ref: "#/components/schemas/Course" }, SCHEMAS)?.map((f) => [f.name, f.required]),
    ).toEqual([
      ["id", true],
      ["title", true],
      ["subtitle", false],
    ]);
    expect(shapeOf({ type: "array", items: { $ref: "#/components/schemas/Bi" } }, SCHEMAS)?.["title"]).toBe(
      "Bi",
    );
    expect(shapeOf({ type: "string" }, SCHEMAS)).toBeNull();
  });
});

describe("sending from the page", () => {
  const c = contract({
    "/api/v1/admin/students/{uid}": {
      get: {
        tags: ["admin"],
        security: BEARER,
        parameters: [
          { in: "path", name: "uid", required: true, schema: { type: "string" } },
          { in: "query", name: "q", required: false, schema: { type: "string" } },
        ],
        responses: {},
      },
    },
    "/api/v1/me": {
      get: { tags: ["me"], security: BEARER, responses: {} },
      delete: { tags: ["me"], security: BEARER, responses: {} },
    },
    "/api/v1/guide": { get: { tags: ["guide"], responses: {} } },
    "/api/v1/admin/reports": { get: { tags: ["reports admin"], security: BEARER, responses: {} } },
  });
  const op = (key: string) => {
    const found = c.operations.find((o) => o.key === key);
    if (!found) throw new Error(key);
    return found;
  };

  it("fills path parameters encoded and sends only the query values given", () => {
    const students = op("GET /api/v1/admin/students/{uid}");
    expect(pathNames(students.path)).toEqual(["uid"]);
    expect(buildUrl(students, { uid: "a b/c", q: "" })).toBe("/api/v1/admin/students/a%20b%2Fc");
    expect(buildUrl(students, { uid: "x", q: " rahim & co " })).toBe(
      "/api/v1/admin/students/x?q=rahim+%26+co",
    );
    expect(buildUrl(students, { uid: "o'neil" })).toBe("/api/v1/admin/students/o%27neil");
    expect(badPathValue("..")).toBe(true);
    expect(badPathValue(".")).toBe(true);
    expect(badPathValue("...")).toBe(false);
  });

  it("tries reads only, and never a student's route with the admin session (D-070)", () => {
    expect(canTry(op("GET /api/v1/guide"))).toBe(true);
    expect(canTry(op("GET /api/v1/admin/students/{uid}"))).toBe(true);
    expect(canTry(op("GET /api/v1/admin/reports"))).toBe(true);
    expect(canTry(op("GET /api/v1/me"))).toBe(false);
    expect(canTry(op("DELETE /api/v1/me"))).toBe(false);
  });
});
