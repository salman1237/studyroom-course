// F061: drives the admin page's "Question reports" view (app/modules/universities/admin_page/admin.js) on a minimal
// DOM stand-in, with fetch answered from a script. Usage: node reports_view.js <admin.js> <reports.json>
// Prints one JSON line: the requests made, the table's cells, and what "Mark done" did.
const vm = require("vm"), fs = require("fs");
class Node_ { constructor() { this.children = []; this.parent = null; this.listeners = {}; } }
class Text_ extends Node_ { constructor(t) { super(); this.data = t; } }
class El extends Node_ {
  constructor(tag) { super(); this.tagName = tag.toUpperCase(); this.attrs = {}; this.hidden = false; this.className = ""; this.disabled = false; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return this.attrs[k] ?? null; }
  addEventListener(e, f) { (this.listeners[e] ||= []).push(f); }
  append(...cs) { for (const c of cs) { const n = c instanceof Node_ ? c : new Text_(String(c)); n.parent = this; this.children.push(n); } }
  replaceChildren(...cs) { this.children = []; this.append(...cs); }
  focus() {}
  get value() { return this._value ?? this.attrs.value ?? ""; }
  set value(v) { this._value = String(v); }
  set textContent(t) { this.children = [new Text_(t)]; }
  get textContent() { return this.children.map((c) => (c instanceof Text_ ? c.data : c.textContent)).join(""); }
}
const all = (n, tag, out = []) => { for (const c of n.children) { if (c.tagName === tag) out.push(c); if (c.children) all(c, tag, out); } return out; };
const byId = {};
for (const id of ["main", "who", "who-name", "sign-out"]) byId[id] = new El("div");
const document = { createElement: (t) => new El(t), createTextNode: (t) => new Text_(t), getElementById: (id) => byId[id] };
const store = { guideAdminToken: "test-admin-token", guideAdminWho: "test_admin" };
const reports = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
const requests = [];
const fetch = async (url, init) => {
  requests.push({ method: init.method, url, auth: init.headers.Authorization || null });
  const reply = (status, body) => ({ status, ok: status < 300, json: async () => body });
  if (init.method === "GET" && url.startsWith("/api/v1/admin/reports?")) {
    const status = new URL(url, "http://x").searchParams.get("status");
    return reply(200, { items: reports.filter((r) => status === "all" || r.status === status) });
  }
  const done = url.match(/^\/api\/v1\/admin\/reports\/([^/]+)\/done$/);
  if (init.method === "POST" && done) {
    const r = reports.find((x) => x.report_id === decodeURIComponent(done[1]));
    Object.assign(r, { status: "done", done_by_username: "test_admin", done_at: "2026-12-25T08:00:00Z" });
    return { status: 204, ok: true, json: async () => null };
  }
  if (url.startsWith("/api/v1/admin/guide/universities")) return reply(200, []);
  return reply(404, { error: { code: "not_found", message: "no", details: {} } });
};
const ctx = vm.createContext({
  document, Node: Node_, window: { scrollTo() {} }, console, URL, fetch,
  sessionStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; }, removeItem: (k) => { delete store[k]; } },
});
vm.runInContext(fs.readFileSync(process.argv[2], "utf8"), ctx);
const main = byId.main;
const settle = () => new Promise((r) => setTimeout(r, 20));
const cells = () => all(main, "TR").slice(1).map((tr) => all(tr, "TD").map((td) => td.textContent));
const buttons = () => all(main, "BUTTON");
const click = (b) => { for (const f of b.listeners.click || []) f({ currentTarget: b, preventDefault() {} }); };
(async () => {
  await settle(); // the list of universities at start
  click(buttons().find((b) => b.textContent === "Question reports"));
  await settle();
  const open = { heading: all(main, "H2")[0].textContent, cells: cells() };
  const noteNodes = all(main, "TD").filter((td) => td.className === "note").map((td) => td.children.map((c) => c.constructor.name));
  click(buttons().find((b) => b.textContent === "Mark done"));
  await settle();
  const afterDone = { notice: all(main, "DIV").find((d) => d.className.startsWith("notice"))?.textContent, cells: cells() };
  click(buttons().find((b) => b.textContent === "Done"));
  await settle();
  const doneTab = { heading: all(main, "H2")[0].textContent, cells: cells() };
  console.log(JSON.stringify({ requests: requests.slice(1), open, noteNodes, afterDone, doneTab }));
})();
