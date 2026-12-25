// The university guide's admin page (F077, D-057). Plain browser JavaScript, no build step, no third-party code.
// Every text from the server is put on the page with textContent, never as HTML, so a document can't run script.
// The Campus365 token lives in sessionStorage: it is gone when the tab closes.
"use strict";

const API = "/api/v1/admin/guide";
const TOKEN_KEY = "guideAdminToken";
const WHO_KEY = "guideAdminWho";

// ---------------------------------------------------------------------------------------------------------------
// Small helpers

function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs || {})) {
    if (value === undefined || value === null || value === false) continue;
    if (key === "on") {
      for (const [event, fn] of Object.entries(value)) el.addEventListener(event, fn);
    } else if (key === "class") {
      el.className = value;
    } else if (value === true) {
      el.setAttribute(key, "");
    } else {
      el.setAttribute(key, String(value));
    }
  }
  for (const child of children.flat()) {
    if (child === undefined || child === null || child === false) continue;
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return el;
}

function show(...nodes) {
  const main = document.getElementById("main");
  main.replaceChildren(...nodes.filter((node) => node !== null && node !== undefined));
  window.scrollTo(0, 0);
}

function notice(kind, text, items) {
  return h("div", { class: `notice ${kind}`, role: kind === "error" ? "alert" : "status" },
    h("div", {}, text),
    items && items.length ? h("ul", {}, items.map((item) => h("li", {}, item))) : null);
}

function when(iso) {
  if (!iso) return "";
  const date = new Date(iso);
  return Number.isNaN(date.getTime()) ? iso : date.toLocaleString();
}

class ApiError extends Error {
  constructor(status, body) {
    super((body && body.error && body.error.message) || `HTTP ${status}`);
    this.status = status;
    this.code = body && body.error && body.error.code;
    this.details = (body && body.error && body.error.details) || {};
  }
}

async function api(method, path, body) {
  const headers = { Accept: "application/json" };
  const token = sessionStorage.getItem(TOKEN_KEY);
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  let response;
  try {
    response = await fetch(path.startsWith("/api/") ? path : API + path, {
      method, headers, body: body === undefined ? undefined : JSON.stringify(body), cache: "no-store",
      credentials: "omit",
    });
  } catch {
    throw new ApiError(0, { error: { message: "No connection to course-service. Check the network and try again." } });
  }
  if (response.status === 204) return null;
  let parsed = null;
  try { parsed = await response.json(); } catch { parsed = null; }
  if (!response.ok) {
    if (response.status === 401 && path !== "/session") {
      forget();
      signInView("Your Campus365 session has ended. Sign in again.");
      throw new ApiError(401, parsed);
    }
    throw new ApiError(response.status, parsed);
  }
  return parsed;
}

function forget() {
  sessionStorage.removeItem(TOKEN_KEY);
  sessionStorage.removeItem(WHO_KEY);
  document.getElementById("who").hidden = true;
}

function showWho() {
  const who = sessionStorage.getItem(WHO_KEY);
  document.getElementById("who").hidden = !who;
  document.getElementById("who-name").textContent = who ? `Signed in as ${who}` : "";
}

// ---------------------------------------------------------------------------------------------------------------
// The document's form: built from a description of the schema (app/modules/universities/document.py).
// Each field gives { el, get }; get() returns the value, or undefined to leave the key out (an unknown fact is an
// absent key, never null). Keys the form doesn't know are kept as they were, so a newer schema never loses data.

const OWNERSHIP = ["public", "private"];
const CATEGORY = ["general", "science_technology", "engineering", "agricultural", "medical", "specialized"];
const ADMISSION_TEST = ["own", "gst", "agricultural", "engineering", "medical", "none"];
const DIVISION = ["Barishal", "Chattogram", "Dhaka", "Khulna", "Mymensingh", "Rajshahi", "Rangpur", "Sylhet"];
const TRAVEL_MODE = ["bus", "train", "launch", "air", "metro", "local"];

const SOURCES = { kind: "refs", label: "Sources (ids from the list at the bottom, comma-separated)" };
const str = (label, extra) => ({ kind: "str", label, ...extra });
const int = (label, extra) => ({ kind: "int", label, ...extra });
const num = (label) => ({ kind: "num", label });
const date = (label) => ({ kind: "date", label });
const url = (label) => ({ kind: "url", label });
const sel = (label, options, optional) => ({ kind: "sel", label, options, optional });
const bi = (label, optional) => ({ kind: "bi", label, optional });
const obj = (label, fields, optional) => ({ kind: "obj", label, fields, optional });
const list = (label, item, itemLabel) => ({ kind: "list", label, item, itemLabel });

const UNIVERSITY = obj("University", {
  id: str("Code (capital letters, e.g. DU)", { code: true }),
  name: bi("Name"),
  short_name: bi("Short name", true),
  profile: obj("Profile", {
    ownership: sel("Public or private", OWNERSHIP),
    category: sel("Type", CATEGORY),
    admission_test: sel("Admission test", ADMISSION_TEST, true),
    established: int("Established (year)"),
    website: url("Website"),
    wikipedia: url("Wikipedia"),
    helplines: list("Helplines", obj("", { label: bi("Label"), phone: str("Phone"), email: str("Email") }), "Helpline"),
    sources: SOURCES,
  }),
  location: obj("Location", {
    division: sel("Division", DIVISION),
    district: str("District"),
    address: bi("Address"),
    lat: num("Latitude"),
    lng: num("Longitude"),
    sources: SOURCES,
  }, true),
  units: list("Admission units", obj("", {
    id: str("Unit id (e.g. A)"),
    name: bi("Unit name"),
    session: str("Session (e.g. 2026-27)"),
    seats: int("Seats"),
    application_fee_bdt: int("Application fee (taka)"),
    application_opens: date("Application opens"),
    application_closes: date("Application closes"),
    exam_date: date("Exam date"),
    exam_note: bi("Exam note", true),
    eligibility: bi("Eligibility", true),
    circular_url: url("Circular (link)"),
    sources: SOURCES,
  }), "Unit"),
  halls: obj("Halls", { count: int("Number of halls"), capacity: int("Students the halls hold"),
    note: bi("Note", true), sources: SOURCES }, true),
  departments: obj("Departments", { items: list("Departments", bi(""), "Department"), sources: SOURCES }, true),
  rankings: list("Rankings", obj("", { name: str("Ranking"), year: int("Year"), rank: str("Rank (e.g. 801-1000)"),
    sources: SOURCES }), "Ranking"),
  transport: list("How to get there", obj("", {
    mode: sel("Mode", TRAVEL_MODE),
    origin: bi("From"),
    description: bi("How"),
    cost_bdt_min: int("Cost from (taka)"),
    cost_bdt_max: int("Cost up to (taka)"),
    sources: SOURCES,
  }), "Route"),
  living: obj("Living costs", { monthly_bdt_min: int("Monthly from (taka)"), monthly_bdt_max: int("Monthly up to (taka)"),
    note: bi("Note"), sources: SOURCES }, true),
  sources: list("Sources", obj("", { id: str("Id (e.g. wiki)"), title: str("Title"), url: url("Link"),
    checked: date("Checked on") }), "Source"),
});

let fieldCount = 0;
function fieldId() { fieldCount += 1; return `f${fieldCount}`; }

function labelled(label, input, hint) {
  const id = fieldId();
  input.id = id;
  return h("div", {}, label ? h("label", { for: id }, label) : null, input, hint ? h("p", { class: "hint" }, hint) : null);
}

function build(spec, value, ctx) {
  switch (spec.kind) {
    case "str": case "url": case "date": {
      const type = spec.kind === "str" ? "text" : spec.kind;
      const input = h("input", { type, value: typeof value === "string" ? value : "", readonly: spec.code && ctx.editing,
        autocomplete: "off", spellcheck: spec.kind === "str" ? "true" : "false" });
      ctx.inputs.push([spec.label, input]);
      return { el: labelled(spec.label, input), get: () => (input.value.trim() === "" ? undefined : input.value.trim()) };
    }
    case "int": case "num": {
      const input = h("input", { type: "number", step: spec.kind === "int" ? "1" : "any",
        value: typeof value === "number" ? String(value) : "" });
      ctx.inputs.push([spec.label, input]);
      return {
        el: labelled(spec.label, input),
        get: () => (input.value.trim() === "" ? undefined : Number(input.value)),
      };
    }
    case "sel": {
      // A required choice starts empty ("choose"), never on the first option: nothing is saved that nobody chose.
      const select = h("select", {},
        h("option", { value: "", disabled: !spec.optional, selected: !value }, spec.optional ? "(not known)" : "(choose)"),
        spec.options.map((o) => h("option", { value: o, selected: o === value }, o)));
      if (value && !spec.options.includes(value)) select.append(h("option", { value, selected: true }, value));
      return { el: labelled(spec.label, select), get: () => (select.value === "" ? undefined : select.value) };
    }
    case "refs": {
      const input = h("input", { type: "text", value: Array.isArray(value) ? value.join(", ") : "", autocomplete: "off" });
      return {
        el: labelled(spec.label, input),
        get: () => input.value.split(",").map((s) => s.trim()).filter(Boolean),
      };
    }
    case "bi": {
      const v = value && typeof value === "object" ? value : {};
      const en = h("input", { type: "text", value: v.en || "", lang: "en" });
      const bn = h("input", { type: "text", value: v.bn || "", lang: "bn" });
      const el = h("div", {}, spec.label ? h("label", {}, spec.label + (spec.optional ? " (optional)" : "")) : null,
        h("div", { class: "pair" }, labelled("English", en), labelled("বাংলা (Bangla)", bn)));
      return {
        el,
        get: () => {
          const out = { en: en.value.trim(), bn: bn.value.trim() };
          if (spec.optional && !out.en && !out.bn) return undefined;
          return out;
        },
      };
    }
    case "obj": {
      const v = value && typeof value === "object" && !Array.isArray(value) ? value : {};
      const parts = Object.entries(spec.fields).map(([key, field]) => [key, build(field, v[key], ctx)]);
      const simple = parts.filter(([, p]) => !p.block);
      const blocks = parts.filter(([, p]) => p.block);
      const body = h("div", {}, h("div", { class: "grid" }, simple.filter(([k]) => !isWide(spec.fields[k])).map(([, p]) => p.el)),
        simple.filter(([k]) => isWide(spec.fields[k])).map(([, p]) => p.el), blocks.map(([, p]) => p.el));
      const extra = Object.fromEntries(Object.entries(v).filter(([key]) => !(key in spec.fields)));
      const get = () => {
        const out = { ...extra };
        for (const [key, part] of parts) {
          const got = part.get();
          if (got !== undefined) out[key] = got;
        }
        return out;
      };
      if (!spec.label) return { el: body, get };
      if (!spec.optional) return { el: h("fieldset", {}, h("legend", {}, spec.label), body), get, block: true };
      const include = h("input", { type: "checkbox", checked: value !== undefined && value !== null });
      const toggle = () => { body.hidden = !include.checked; };
      include.addEventListener("change", toggle);
      toggle();
      const el = h("fieldset", {}, h("legend", {}, h("label", { class: "check" }, include, spec.label)),
        h("p", { class: "hint" }, "Leave unticked when nothing about it is sourced: the app then says it isn't collected yet."),
        body);
      return { el, get: () => (include.checked ? get() : undefined), block: true };
    }
    case "list": {
      const items = h("div", {});
      const rows = [];
      const add = (itemValue) => {
        const part = build(spec.item, itemValue, ctx);
        const row = { part };
        const remove = h("button", { type: "button", class: "danger", on: { click: () => {
          rows.splice(rows.indexOf(row), 1);
          row.el.remove();
        } } }, "Remove");
        row.el = h("div", { class: "item" }, h("div", { class: "item-head" }, h("strong", {}, spec.itemLabel), remove), part.el);
        rows.push(row);
        items.append(row.el);
      };
      (Array.isArray(value) ? value : []).forEach(add);
      const el = h("fieldset", {}, h("legend", {}, spec.label), items,
        h("button", { type: "button", class: "ghost", on: { click: () => add(undefined) } }, `Add ${spec.itemLabel.toLowerCase()}`));
      return { el, get: () => rows.map((r) => r.part.get()).filter((v) => v !== undefined), block: true };
    }
    default:
      throw new Error(`unknown field kind ${spec.kind}`);
  }
}

// Labels of the number and date fields the browser can't read (they would come back empty and drop the fact).
// Fields of a removed row or an unticked section are left out: they are not sent.
function unreadableFields(ctx) {
  return ctx.inputs
    .filter(([, input]) => input.isConnected && !input.closest("[hidden]") && input.validity.badInput)
    .map(([label]) => label);
}

function isWide(field) { return field.kind === "bi" || field.kind === "refs"; }

const BLANK = {
  id: "", name: { en: "", bn: "" },
  profile: { sources: [] },
  units: [], rankings: [], transport: [], sources: [],
};

// ---------------------------------------------------------------------------------------------------------------
// Views

function signInView(message) {
  forget();
  const email = h("input", { type: "email", autocomplete: "username", required: true });
  const password = h("input", { type: "password", autocomplete: "current-password", required: true });
  const status = h("div", {}, message ? notice("error", message) : null);
  const button = h("button", { type: "submit" }, "Sign in");
  const form = h("form", { class: "card narrow", novalidate: true, on: { submit: async (event) => {
    event.preventDefault();
    button.disabled = true;
    status.replaceChildren();
    try {
      const session = await api("POST", "/session", { email: email.value.trim(), password: password.value });
      sessionStorage.setItem(TOKEN_KEY, session.token);
      sessionStorage.setItem(WHO_KEY, session.username || session.uid);
      password.value = "";
      showWho();
      await listView();
    } catch (error) {
      status.replaceChildren(notice("error", error.message));
    } finally {
      button.disabled = false;
    }
  } } },
  h("h2", {}, "Sign in"),
  h("p", { class: "muted" }, "Use your Campus365 account. Only accounts on the guide's admin list can edit."),
  status, labelled("Email", email), labelled("Password", password), h("p", {}, button));
  show(form);
  email.focus();
}

async function listView(message) {
  show(h("p", { class: "muted" }, "Loading…"));
  let rows;
  try {
    rows = await api("GET", "/universities");
  } catch (error) {
    if (error.status === 401) return;
    show(notice("error", error.message), h("button", { type: "button", on: { click: () => listView() } }, "Try again"));
    return;
  }
  const search = h("input", { type: "search", placeholder: "Search by code or name", "aria-label": "Search" });
  const body = h("tbody", {});
  const render = () => {
    const q = search.value.trim().toLowerCase();
    const shown = rows.filter((r) => !q || r.id.toLowerCase().includes(q) || r.name.en.toLowerCase().includes(q)
      || r.name.bn.includes(q));
    body.replaceChildren(...shown.map((r) => h("tr", {},
      h("td", {}, h("strong", {}, r.id)),
      h("td", {}, r.name.en, h("div", { class: "muted", lang: "bn" }, r.name.bn)),
      h("td", {}, r.ownership),
      h("td", {}, r.edited_at ? h("span", { class: "chip" }, `edited ${when(r.edited_at)}`) : h("span", { class: "muted" }, "from the files")),
      h("td", {}, h("button", { type: "button", class: "ghost", on: { click: () => editView(r.id) } }, "Edit")))));
  };
  search.addEventListener("input", render);
  render();
  show(
    message ? notice("ok", message) : null,
    h("div", { class: "card" },
      h("div", { class: "row" }, h("h2", { class: "grow" }, `Universities (${rows.length})`),
        h("button", { type: "button", class: "ghost", on: { click: () => reportsView("open") } }, "Question reports"),
        h("button", { type: "button", class: "ghost", on: { click: () => historyView() } }, "Recent changes"),
        h("button", { type: "button", on: { click: () => editView(null) } }, "Add university")),
      h("p", {}, search),
      h("table", {}, h("thead", {}, h("tr", {}, h("th", {}, "Code"), h("th", {}, "Name"), h("th", {}, "Type"),
        h("th", {}, "Last change"), h("th", {}, ""))), body)));
  search.focus();
}

async function editView(id) {
  show(h("p", { class: "muted" }, "Loading…"));
  let stored = null;
  if (id !== null) {
    try {
      stored = await api("GET", `/universities/${encodeURIComponent(id)}`);
    } catch (error) {
      if (error.status === 401) return;
      show(notice("error", error.message), h("button", { type: "button", on: { click: () => listView() } }, "Back"));
      return;
    }
  }
  const ctx = { editing: id !== null, inputs: [] };
  const form = build(UNIVERSITY, stored ? stored.doc : BLANK, ctx);
  const status = h("div", {});
  const save = h("button", { type: "button" }, id === null ? "Add to the guide" : "Save");
  const history = h("div", {});
  save.addEventListener("click", async () => {
    // A number or date the browser can't read comes back empty: refuse, never drop the fact silently.
    const unreadable = unreadableFields(ctx);
    if (unreadable.length) {
      status.replaceChildren(notice("error", "Nothing was saved. These fields hold something that isn't a number or a date:", unreadable));
      status.scrollIntoView();
      return;
    }
    const doc = form.get();
    const target = id !== null ? id : (doc.id || "");
    if (!/^[A-Z][A-Z0-9-]{1,15}$/.test(target)) {
      status.replaceChildren(notice("error", "The code must be 2 to 16 capital letters, digits or dashes, starting with a letter."));
      status.scrollIntoView();
      return;
    }
    save.disabled = true;
    status.replaceChildren(notice("ok", "Saving…"));
    try {
      const saved = await api("PUT", `/universities/${encodeURIComponent(target)}`, { doc, version: stored ? stored.version : null });
      await listView(saved.changed ? `${target} saved. The app shows it on its next refresh.` : `${target} had no changes.`);
    } catch (error) {
      if (error.status === 401) return;
      if (error.code === "document_invalid") {
        status.replaceChildren(notice("error", "Nothing was saved. Fix these, then save again:", error.details.problems || []));
      } else if (error.code === "edit_conflict") {
        const copy = h("textarea", { readonly: true, "aria-label": "Your edits as JSON" });
        copy.value = JSON.stringify(doc, null, 2);
        status.replaceChildren(notice("error", `${error.message} Your edits are below as JSON, so you can copy them first.`),
          copy, h("p", {}, h("button", { type: "button", class: "ghost", on: { click: () => editView(target) } }, "Reload the saved version")));
      } else {
        status.replaceChildren(notice("error", `Nothing was saved: ${error.message}`));
      }
      status.scrollIntoView();
    } finally {
      save.disabled = false;
    }
  });
  show(
    h("p", {}, h("button", { type: "button", class: "ghost", on: { click: () => listView() } }, "← All universities")),
    h("div", { class: "card" },
      h("h2", {}, id === null ? "Add a university" : `Edit ${id}`),
      stored ? h("p", { class: "muted" }, stored.edited_at
        ? `Last saved in this panel ${when(stored.edited_at)} by ${stored.edited_by}.`
        : "As loaded from the content files; nobody has edited it here yet.") : null,
      h("p", { class: "hint" }, "Every section names the sources it comes from (their ids, listed under Sources at the bottom). "
        + "Leave a fact empty when no source gives it: never guess. Dates are checked, and saving is refused if the "
        + "document isn't valid."),
      status, form.el,
      h("div", { class: "sticky row" }, save, h("button", { type: "button", class: "ghost", on: { click: () => listView() } }, "Cancel"))),
    history);
  if (id !== null) loadHistory(history, id);
}

async function loadHistory(container, id) {
  try {
    const changes = await api("GET", `/changes?university_id=${encodeURIComponent(id)}&limit=20`);
    container.replaceChildren(changesCard(`Changes to ${id}`, changes, false));
  } catch (error) {
    if (error.status !== 401) container.replaceChildren(notice("error", error.message));
  }
}

function changesCard(title, changes, withUniversity) {
  return h("div", { class: "card" }, h("h3", {}, title),
    changes.length === 0 ? h("p", { class: "muted" }, "No saves in the panel yet.") : h("table", {},
      h("thead", {}, h("tr", {}, h("th", {}, "When"), withUniversity ? h("th", {}, "University") : null, h("th", {}, "What"),
        h("th", {}, "Who"))),
      h("tbody", {}, changes.map((c) => h("tr", {}, h("td", {}, when(c.at)), withUniversity ? h("td", {}, c.university_id) : null,
        h("td", {}, c.action === "create" ? "added" : "edited"),
        h("td", {}, c.by_username ? `${c.by_username} (${c.by_uid})` : c.by_uid))))));
}

async function historyView() {
  show(h("p", { class: "muted" }, "Loading…"));
  try {
    const changes = await api("GET", "/changes?limit=100");
    show(h("p", {}, h("button", { type: "button", class: "ghost", on: { click: () => listView() } }, "← All universities")),
      changesCard("Recent changes", changes, true));
  } catch (error) {
    if (error.status !== 401) show(notice("error", error.message));
  }
}

// Question reports (F061, Q-07): what students reported about a question. Closing one only records that staff dealt
// with it; a fix to the question itself comes from the importer (docs/Content_Pipeline.md §8), never from this page.

const REPORTS = "/api/v1/admin/reports";
const REASON_LABEL = {
  wrong_answer: "Wrong answer key", wrong_question: "Question is wrong", typo: "Typo or spelling",
  image: "Image or formula broken", other: "Something else",
};
const STATUS_TABS = [["open", "Open"], ["done", "Done"], ["all", "All"]];

async function reportsView(status, message) {
  show(h("p", { class: "muted" }, "Loading…"));
  let items;
  try {
    items = (await api("GET", `${REPORTS}?status=${encodeURIComponent(status)}&limit=500`)).items;
  } catch (error) {
    if (error.status === 401) return;
    show(notice("error", error.message),
      h("button", { type: "button", on: { click: () => reportsView(status) } }, "Try again"));
    return;
  }
  const close = async (button, item) => {
    button.disabled = true;
    try {
      await api("POST", `${REPORTS}/${encodeURIComponent(item.report_id)}/done`);
      await reportsView(status, `Report on ${item.note_code} question ${item.num} marked done.`);
    } catch (error) {
      button.disabled = false;
      if (error.status !== 401) show(notice("error", error.message),
        h("button", { type: "button", on: { click: () => reportsView(status) } }, "Back to reports"));
    }
  };
  const rows = items.map((item) => {
    const action = item.status === "open"
      ? h("button", { type: "button", class: "ghost", on: { click: (event) => close(event.currentTarget, item) } },
        "Mark done")
      : h("span", { class: "muted" }, `done ${when(item.done_at)}${item.done_by_username ? ` by ${item.done_by_username}` : ""}`);
    return h("tr", {},
      h("td", {}, when(item.updated_at || item.created_at)),
      h("td", {}, h("strong", {}, item.note_code), h("div", { class: "muted" }, item.release)),
      h("td", {}, `Q${item.num}`, h("div", { class: "muted" }, `${item.subject_id} · ${item.question_id}`)),
      h("td", {}, REASON_LABEL[item.reason] || item.reason),
      h("td", { class: "note" }, item.note === null ? h("span", { class: "muted" }, "no note") : item.note),
      h("td", {}, item.status === "open" ? String(item.reporters) : ""),
      h("td", {}, action));
  });
  show(
    message ? notice("ok", message) : null,
    h("p", {}, h("button", { type: "button", class: "ghost", on: { click: () => listView() } }, "← All universities")),
    h("div", { class: "card" },
      h("div", { class: "row" }, h("h2", { class: "grow" }, `Question reports (${items.length})`),
        STATUS_TABS.map(([value, label]) => h("button", {
          type: "button", class: value === status ? "" : "ghost", "aria-pressed": value === status ? "true" : "false",
          on: { click: () => reportsView(value) },
        }, label))),
      h("p", { class: "muted" }, "What students reported. Marking one done only records that it was dealt with: "
        + "a fix to the question comes from the question bank and the importer, never from this page."),
      items.length === 0 ? h("p", { class: "muted" }, status === "open" ? "No open reports." : "No reports.")
        : h("table", {}, h("thead", {}, h("tr", {}, h("th", {}, "Last reported"), h("th", {}, "Paper"),
          h("th", {}, "Question"), h("th", {}, "Reason"), h("th", {}, "Note"), h("th", {}, "Open reports"),
          h("th", {}, ""))), h("tbody", {}, rows))));
}

document.getElementById("sign-out").addEventListener("click", async () => {
  try { await api("DELETE", "/session"); } catch { /* signed out here either way */ }
  signInView();
});

if (sessionStorage.getItem(TOKEN_KEY)) {
  showWho();
  listView();
} else {
  signInView();
}
