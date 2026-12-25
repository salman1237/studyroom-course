/** A fake course-service for tests: answers fetch() by "METHOD /path" and records every call. */
export interface Call {
  method: string;
  path: string;
  search: string;
  headers: Record<string, string>;
  body: unknown;
}

export type Reply = { status: number; body?: unknown } | "network";
type Handler = Reply | ((call: Call) => Reply);

export function json(status: number, body?: unknown): Reply {
  return body === undefined ? { status } : { status, body };
}

export function envelope(status: number, code: string, message: string, details: object = {}): Reply {
  return { status, body: { error: { code, message, details } } };
}

export function fakeApi(routes: Record<string, Handler>) {
  const calls: Call[] = [];
  const fetchMock = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(String(input), "http://console.test");
    const method = init?.method ?? "GET";
    const headers = Object.fromEntries(new Headers(init?.headers).entries());
    const body = typeof init?.body === "string" ? (JSON.parse(init.body) as unknown) : null;
    const call: Call = { method, path: url.pathname, search: url.search, headers, body };
    calls.push(call);
    const handler = routes[`${method} ${url.pathname}`];
    const reply =
      typeof handler === "function" ? handler(call) : (handler ?? json(404, { detail: "no route" }));
    if (reply === "network") throw new TypeError("Failed to fetch");
    return new Response(reply.body === undefined ? null : JSON.stringify(reply.body), {
      status: reply.status,
      headers: { "Content-Type": "application/json" },
    });
  });
  vi.stubGlobal("fetch", fetchMock);
  return { calls, fetchMock };
}

export const READY = { "GET /api/v1/health/ready": json(200, { status: "ok", database: "ok" }) };
export const ADMIN = { uid: "11111111-1111-4111-8111-111111111111", username: "test admin" };
export const STUDENT_UID = "22222222-2222-4222-8222-222222222222";
