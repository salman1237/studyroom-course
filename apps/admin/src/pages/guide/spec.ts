/** The university guide document as the editor sees it (F086): a description of
 * apps/backend/app/modules/universities/document.py, and `clean`, which turns what the form holds into the document
 * that is saved.
 *
 * While editing, the form keeps what the admin typed (a number field holds its text, a source list its
 * comma-separated text). `clean` runs on save: it trims text, leaves out empty facts (an unknown fact is an absent
 * key, never null or ""), reads numbers and refuses any it can't, and keeps every key the form doesn't know exactly
 * as it was, so a newer schema never loses data. A stored document comes back out of `clean` unchanged. */

export type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
export type JsonObject = { [key: string]: Json };

export const OWNERSHIP = ["public", "private"] as const;
export const CATEGORY = [
  "general",
  "science_technology",
  "engineering",
  "agricultural",
  "medical",
  "specialized",
] as const;
export const ADMISSION_TEST = ["own", "gst", "agricultural", "engineering", "medical", "none"] as const;
export const DIVISION = [
  "Barishal",
  "Chattogram",
  "Dhaka",
  "Khulna",
  "Mymensingh",
  "Rajshahi",
  "Rangpur",
  "Sylhet",
] as const;
export const TRAVEL_MODE = ["bus", "train", "launch", "air", "metro", "local"] as const;

export const LABELS: Record<string, string> = {
  public: "Public",
  private: "Private",
  general: "General",
  science_technology: "Science & technology",
  engineering: "Engineering",
  agricultural: "Agricultural",
  medical: "Medical",
  specialized: "Specialized",
  own: "Its own test",
  gst: "GST cluster",
  none: "No admission test",
  bus: "Bus",
  train: "Train",
  launch: "Launch",
  air: "Air",
  metro: "Metro",
  local: "Local (rickshaw, van, CNG, city bus)",
};

export type Spec =
  | { kind: "str" | "url" | "date"; label: string; code?: boolean }
  | { kind: "int" | "num"; label: string }
  | { kind: "sel"; label: string; options: readonly string[]; optional?: boolean }
  | { kind: "refs"; label: string }
  | { kind: "bi"; label: string; optional?: boolean }
  | { kind: "obj"; label: string; fields: Record<string, Spec>; optional?: boolean }
  | { kind: "list"; label: string; item: Spec; itemLabel: string };

const SOURCES: Spec = { kind: "refs", label: "Sources" };
const str = (label: string, code = false): Spec => ({ kind: "str", label, ...(code ? { code } : {}) });
const int = (label: string): Spec => ({ kind: "int", label });
const num = (label: string): Spec => ({ kind: "num", label });
const date = (label: string): Spec => ({ kind: "date", label });
const url = (label: string): Spec => ({ kind: "url", label });
const sel = (label: string, options: readonly string[], optional = false): Spec => ({
  kind: "sel",
  label,
  options,
  ...(optional ? { optional } : {}),
});
const bi = (label: string, optional = false): Spec => ({
  kind: "bi",
  label,
  ...(optional ? { optional } : {}),
});
const obj = (label: string, fields: Record<string, Spec>, optional = false): Spec => ({
  kind: "obj",
  label,
  fields,
  ...(optional ? { optional } : {}),
});
const list = (label: string, item: Spec, itemLabel: string): Spec => ({
  kind: "list",
  label,
  item,
  itemLabel,
});

/** The document's sections, in the order the editor shows them. */
export const SECTIONS: Record<string, Spec> = {
  id: str("Code (capital letters, e.g. DU)", true),
  name: bi("Name"),
  short_name: bi("Short name", true),
  profile: obj("Profile", {
    ownership: sel("Public or private", OWNERSHIP),
    category: sel("Type", CATEGORY),
    admission_test: sel("Admission test", ADMISSION_TEST, true),
    established: int("Established (year)"),
    website: url("Website"),
    wikipedia: url("Wikipedia"),
    helplines: list(
      "Helplines",
      obj("", { label: bi("Label"), phone: str("Phone"), email: str("Email") }),
      "Helpline",
    ),
    sources: SOURCES,
  }),
  location: obj(
    "Location",
    {
      division: sel("Division", DIVISION),
      district: str("District"),
      address: bi("Address"),
      lat: num("Latitude"),
      lng: num("Longitude"),
      sources: SOURCES,
    },
    true,
  ),
  campus: obj(
    "Campus",
    {
      intro: bi("What it is", true),
      facilities: bi("What the campus has", true),
      directions: bi("How to get there (one text)", true),
      sources: SOURCES,
    },
    true,
  ),
  units: list(
    "Admission units",
    obj("", {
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
    }),
    "Unit",
  ),
  halls: obj(
    "Halls",
    {
      count: int("Number of halls"),
      capacity: int("Students the halls hold"),
      note: bi("Note", true),
      sources: SOURCES,
    },
    true,
  ),
  departments: obj(
    "Departments",
    { items: list("Departments", bi(""), "Department"), sources: SOURCES },
    true,
  ),
  rankings: list(
    "Rankings",
    obj("", { name: str("Ranking"), year: int("Year"), rank: str("Rank (e.g. 801-1000)"), sources: SOURCES }),
    "Ranking",
  ),
  transport: list(
    "How to get there",
    obj("", {
      mode: sel("Mode", TRAVEL_MODE),
      origin: bi("From"),
      description: bi("How"),
      cost_bdt_min: int("Cost from (taka)"),
      cost_bdt_max: int("Cost up to (taka)"),
      sources: SOURCES,
    }),
    "Route",
  ),
  living: obj(
    "Living costs",
    {
      monthly_bdt_min: int("Monthly from (taka)"),
      monthly_bdt_max: int("Monthly up to (taka)"),
      note: bi("Note"),
      sources: SOURCES,
    },
    true,
  ),
  sources: list(
    "Sources",
    obj("", {
      id: str("Id (e.g. wiki)"),
      title: str("Title"),
      url: url("Link"),
      checked: date("Checked on"),
    }),
    "Source",
  ),
};

export const UNIVERSITY: Extract<Spec, { kind: "obj" }> = {
  kind: "obj",
  label: "University",
  fields: SECTIONS,
};

/** A new university: the required choices start empty, so nothing is saved that nobody chose. */
export function blankDocument(): JsonObject {
  return {
    id: "",
    name: { en: "", bn: "" },
    profile: { helplines: [], sources: [] },
    units: [],
    rankings: [],
    transport: [],
    sources: [],
  };
}

export function isObject(value: Json | undefined): value is JsonObject {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** The cleaned document, or the labels of the number fields that hold something that isn't a number. */
export type Cleaned = { ok: true; doc: JsonObject } | { ok: false; unreadable: string[] };

export function cleanDocument(doc: JsonObject): Cleaned {
  const unreadable: string[] = [];
  const out = clean(UNIVERSITY, doc, unreadable);
  if (unreadable.length > 0) return { ok: false, unreadable };
  return { ok: true, doc: isObject(out) ? out : {} };
}

/** One field's saved value; undefined leaves the key out. A value of a type the form doesn't expect is kept as it
 * was (the server checks the document and says what is wrong). */
export function clean(spec: Spec, value: Json | undefined, unreadable: string[]): Json | undefined {
  if (value === undefined || value === null) return undefined;
  switch (spec.kind) {
    case "str":
    case "url":
    case "date": {
      if (typeof value !== "string") return value;
      const text = value.trim();
      return text === "" ? undefined : text;
    }
    case "int":
    case "num": {
      if (typeof value !== "string") return value;
      const text = value.trim();
      if (text === "") return undefined;
      const n = Number(text);
      const ok =
        /^-?\d+(\.\d+)?$/.test(text) && Number.isFinite(n) && (spec.kind === "num" || Number.isInteger(n));
      if (!ok) {
        unreadable.push(spec.label);
        return undefined;
      }
      return n;
    }
    case "sel":
      return value === "" ? undefined : value;
    case "refs": {
      if (Array.isArray(value)) return value;
      if (typeof value !== "string") return value;
      return value
        .split(",")
        .map((s) => s.trim())
        .filter(Boolean);
    }
    case "bi": {
      if (!isObject(value)) return value;
      const en = typeof value["en"] === "string" ? value["en"].trim() : (value["en"] ?? "");
      const bn = typeof value["bn"] === "string" ? value["bn"].trim() : (value["bn"] ?? "");
      if (spec.optional && en === "" && bn === "") return undefined;
      return { ...value, en, bn };
    }
    case "obj": {
      if (!isObject(value)) return value;
      const out: JsonObject = {};
      for (const [key, v] of Object.entries(value)) {
        const field = spec.fields[key];
        if (field === undefined) {
          out[key] = v; // a key the form doesn't know: kept exactly
          continue;
        }
        const got = clean(field, v, unreadable);
        if (got !== undefined) out[key] = got;
      }
      return out;
    }
    case "list": {
      if (!Array.isArray(value)) return value;
      return value.map((v) => clean(spec.item, v, unreadable)).filter((v): v is Json => v !== undefined);
    }
  }
}

/** The source ids the document lists (for the hint beside every "Sources" field). */
export function sourceIds(doc: JsonObject): string[] {
  const sources = doc["sources"];
  if (!Array.isArray(sources)) return [];
  return sources.flatMap((s) =>
    isObject(s) && typeof s["id"] === "string" && s["id"].trim() ? [s["id"].trim()] : [],
  );
}

export const CODE = /^[A-Z][A-Z0-9-]{1,15}$/;
