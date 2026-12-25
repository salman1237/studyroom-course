// F077: runs the admin page's form builder (app/modules/universities/admin_page/admin.js) on a minimal DOM stand-in.
// Usage: node form_roundtrip.js <admin.js> <documents.json>   (a JSON list of stored documents)
// Prints one JSON line: {"changed": [ids whose round trip through the form differs], "blank": <a new university's form>}.
// Run by test_admin.py; written by the F077 reviewer, kept as a test.
const vm = require("vm"), fs = require("fs");
class Node_ { constructor() { this.children = []; this.parent = null; this.listeners = {}; } }
class Text_ extends Node_ { constructor(t) { super(); this.data = t; } }
class El extends Node_ {
  constructor(tag) { super(); this.tagName = tag.toUpperCase(); this.attrs = {}; this._value = undefined; this._checked = undefined; this.hidden = false; this.className = ""; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return this.attrs[k] ?? null; }
  addEventListener(e, f) { (this.listeners[e] ||= []).push(f); }
  append(...cs) { for (const c of cs) { const n = c instanceof Node_ ? c : new Text_(String(c)); n.parent = this; this.children.push(n); } }
  replaceChildren(...cs) { this.children = []; this.append(...cs); }
  remove() { if (this.parent) this.parent.children.splice(this.parent.children.indexOf(this), 1); }
  focus() {} scrollIntoView() {}
  get isConnected() { let n = this; while (n.parent) n = n.parent; return n === rootNode; }
  closest(selector) {
    if (selector !== "[hidden]") throw new Error(`closest(${selector}) is not in the stand-in`);
    for (let n = this; n; n = n.parent) if (n.hidden) return n;
    return null;
  }
  set textContent(t) { this.children = [new Text_(t)]; }
  get options() { const out = []; const walk = (n) => { for (const c of n.children) { if (c.tagName === "OPTION") out.push(c); if (c.children) walk(c); } }; walk(this); return out; }
  get value() {
    if (this.tagName === "SELECT") { const o = this.options; const s = o.find((x) => "selected" in x.attrs) || o[0]; return s ? s.attrs.value ?? "" : ""; }
    if (this._value !== undefined) return this._value;
    return this.attrs.value ?? "";
  }
  set value(v) { this._value = String(v); }
  get checked() { return this._checked !== undefined ? this._checked : "checked" in this.attrs; }
  set checked(v) { this._checked = v; }
}
const rootNode = new El("main");
const byId = {};
for (const id of ["main", "who", "who-name", "sign-out"]) byId[id] = new El("div");
const document = { createElement: (t) => new El(t), createTextNode: (t) => new Text_(t), getElementById: (id) => byId[id] };
const store = {};
const ctx = vm.createContext({
  document, Node: Node_, window: { scrollTo() {} }, console,
  sessionStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; }, removeItem: (k) => { delete store[k]; } },
  fetch: async () => { throw new Error("no fetch"); },
});
vm.runInContext(fs.readFileSync(process.argv[2], "utf8"), ctx);
const canon = (v) => JSON.stringify(v, (k, x) => (x && typeof x === "object" && !Array.isArray(x) ? Object.fromEntries(Object.entries(x).sort()) : x));
const changed = [];
for (const doc of JSON.parse(fs.readFileSync(process.argv[3], "utf8"))) {
  ctx.__doc = doc;
  const got = vm.runInContext("build(UNIVERSITY, __doc, { editing: true, inputs: [] }).get()", ctx);
  if (canon(got) !== canon(doc)) changed.push(doc.id);
}
const blank = vm.runInContext("build(UNIVERSITY, BLANK, { editing: false, inputs: [] }).get()", ctx);

// Unreadable fields: a number the browser can't read refuses the save, unless its section is unticked.
ctx.__doc = JSON.parse(fs.readFileSync(process.argv[3], "utf8")).find((d) => d.halls && d.units && d.units.length);
const unreadable = vm.runInContext(`(() => {
  const ctx = { editing: true, inputs: [] };
  const form = build(UNIVERSITY, __doc, ctx);
  __root.append(form.el);
  const field = (label) => ctx.inputs.find(([l]) => l === label)[1];
  for (const [, input] of ctx.inputs) input.validity = { badInput: false };
  const out = { none: unreadableFields(ctx) };
  field("Seats").validity = { badInput: true };
  out.seats = unreadableFields(ctx);
  field("Seats").validity = { badInput: false };
  field("Number of halls").validity = { badInput: true };
  out.halls = unreadableFields(ctx);
  let section = field("Number of halls");
  while (section.tagName !== "FIELDSET") section = section.parent;
  const tick = section.children[0].children[0].children[0];
  tick.checked = false;
  tick.listeners.change.forEach((f) => f());
  out.hallsUnticked = unreadableFields(ctx);
  // An optional choice can always go back to "(not known)"; a required one starts on a disabled "(choose)".
  const select = (text) => {
    const walk = (n) => {
      for (const c of n.children || []) {
        if (c.tagName === "LABEL" && c.children[0] && c.children[0].data === text) return c.parent.children[1];
        const found = walk(c);
        if (found) return found;
      }
      return null;
    };
    return walk(form.el);
  };
  const empty = (text) => select(text).options[0];
  out.emptyChoice = {
    admissionTest: [empty("Admission test").children[0].data, "disabled" in empty("Admission test").attrs],
    ownership: [empty("Public or private").children[0].data, "disabled" in empty("Public or private").attrs],
  };
  return out;
})()`, Object.assign(ctx, { __root: rootNode }));
console.log(JSON.stringify({ changed, blank, unreadable }));
