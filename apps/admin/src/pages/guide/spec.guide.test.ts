import { blankDocument, clean, cleanDocument, type JsonObject, SECTIONS, sourceIds, type Spec } from "./spec";

// Every real document of the guide (F075), exactly as committed in content/universities/.
const FILES = import.meta.glob<{ default: JsonObject }>("../../../../../content/universities/*.json", {
  eager: true,
});
// course-service's test fixtures: TU is the only document with departments, transport, living, unit seats and hall
// capacity, so those sections are round-tripped too
const FIXTURES = import.meta.glob<{ default: JsonObject }>(
  "../../../../backend/tests/modules/universities/fixtures/*.json",
  { eager: true },
);
const DOCS = Object.entries({ ...FILES, ...FIXTURES }).map(([path, mod]) => [path, mod.default] as const);

function copy<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

describe("the editor's save", () => {
  it("keeps every stored document exactly and guesses nothing", () => {
    expect(DOCS.length).toBeGreaterThanOrEqual(172);
    expect(DOCS.some(([path]) => path.endsWith("/TU.json"))).toBe(true);
    for (const [path, doc] of DOCS) {
      const cleaned = cleanDocument(copy(doc));
      expect(cleaned, path).toEqual({ ok: true, doc });
    }
  });

  it("keeps keys the form doesn't know, at any depth", () => {
    const first = DOCS[0];
    if (!first) throw new Error("no guide documents");
    const doc = copy(first[1]);
    (doc["profile"] as JsonObject)["accreditation"] = { body: "a key a newer schema adds" };
    doc["future_section"] = [1, "two", { three: null }];
    expect(cleanDocument(copy(doc))).toEqual({ ok: true, doc });
  });

  it("reads what the admin typed: trimmed text, numbers, source lists; empty facts left out", () => {
    const typed: JsonObject = {
      id: " NW ",
      name: { en: " New University ", bn: " নতুন বিশ্ববিদ্যালয় " },
      short_name: { en: "", bn: " " },
      profile: {
        ownership: "public",
        category: "general",
        admission_test: "",
        established: " 1999 ",
        website: "",
        helplines: [],
        sources: " site , ugc ,, ",
      },
      units: [
        { id: "A", name: { en: "Unit A", bn: "ক ইউনিট" }, session: "2026-27", seats: "", sources: "site" },
      ],
      location: {
        division: "Dhaka",
        district: "Dhaka",
        address: { en: "a", bn: "b" },
        lat: "23.73",
        lng: "90.4",
        sources: ["site"],
      },
      sources: [{ id: "site", title: " Site ", url: "https://example.com/", checked: "2026-12-20" }],
    };
    expect(cleanDocument(typed)).toEqual({
      ok: true,
      doc: {
        id: "NW",
        name: { en: "New University", bn: "নতুন বিশ্ববিদ্যালয়" },
        profile: {
          ownership: "public",
          category: "general",
          established: 1999,
          helplines: [],
          sources: ["site", "ugc"],
        },
        units: [{ id: "A", name: { en: "Unit A", bn: "ক ইউনিট" }, session: "2026-27", sources: ["site"] }],
        location: {
          division: "Dhaka",
          district: "Dhaka",
          address: { en: "a", bn: "b" },
          lat: 23.73,
          lng: 90.4,
          sources: ["site"],
        },
        sources: [{ id: "site", title: "Site", url: "https://example.com/", checked: "2026-12-20" }],
      },
    });
  });

  it.each([
    ["seats", { units: [{ id: "A", seats: "12a" }] }, ["Seats"]],
    ["a decimal in a whole number", { units: [{ id: "A", seats: "1.5" }] }, ["Seats"]],
    ["a latitude with a comma", { location: { lat: "23,7" } }, ["Latitude"]],
    ["an exponent", { halls: { count: "1e3" } }, ["Number of halls"]],
  ])("refuses a number it can't read (%s)", (_name, doc, fields) => {
    expect(cleanDocument({ ...blankDocument(), ...(doc as JsonObject) })).toEqual({
      ok: false,
      unreadable: fields,
    });
  });

  it("an unticked section isn't sent (the form removes its key), whatever it held", () => {
    const doc: JsonObject = { ...blankDocument() };
    const cleaned = cleanDocument(doc);
    expect(cleaned.ok && "halls" in cleaned.doc).toBe(false);
    // ticked with a bad number, the save is refused
    expect(cleanDocument({ ...blankDocument(), halls: { count: "abc" } })).toEqual({
      ok: false,
      unreadable: ["Number of halls"],
    });
  });

  it("a new university starts with nothing chosen", () => {
    expect(cleanDocument(blankDocument())).toEqual({
      ok: true,
      doc: {
        name: { en: "", bn: "" },
        profile: { helplines: [], sources: [] },
        units: [],
        rankings: [],
        transport: [],
        sources: [],
      },
    });
  });

  it("keeps a required pair even when empty (course-service says what is missing), drops an optional one", () => {
    const unreadable: string[] = [];
    expect(clean(SECTIONS["name"] as Spec, { en: " ", bn: "" }, unreadable)).toEqual({ en: "", bn: "" });
    expect(clean(SECTIONS["short_name"] as Spec, { en: " ", bn: "" }, unreadable)).toBeUndefined();
    expect(unreadable).toEqual([]);
  });

  it("lists the document's source ids for the hints", () => {
    expect(sourceIds({ sources: [{ id: " wiki " }, { id: "" }, { title: "no id" }, "x"] })).toEqual(["wiki"]);
    expect(sourceIds({})).toEqual([]);
  });
});
