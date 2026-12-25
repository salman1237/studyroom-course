import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { GuideChange, GuideRow } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";
import type { JsonObject } from "./guide/spec";

const TOKEN_KEY = "admission-aid.admin.token";
const LIST = "/api/v1/admin/guide/universities";

function row(changes: Partial<GuideRow> = {}): GuideRow {
  return {
    id: "TU",
    name: { en: "Test University", bn: "টেস্ট বিশ্ববিদ্যালয়" },
    ownership: "public",
    category: "general",
    division: "Dhaka",
    unit_count: 2,
    oldest_check: "2026-12-01",
    version: "sha256:v1",
    updated_at: "2026-12-20T04:00:00Z",
    edited_by: null,
    edited_at: null,
    ...changes,
  };
}

const ROWS: GuideRow[] = [
  row(),
  row({
    id: "PU",
    name: { en: "Private Institute", bn: "প্রাইভেট ইনস্টিটিউট" },
    ownership: "private",
    category: "engineering",
    division: "Chattogram",
    unit_count: 0,
    oldest_check: "2025-01-10",
    edited_by: ADMIN.uid,
    edited_at: "2026-12-24T06:00:00Z",
  }),
  row({
    id: "NL",
    name: { en: "No Location College", bn: "অবস্থানহীন কলেজ" },
    division: null,
    oldest_check: null,
  }),
];

function doc(): JsonObject {
  return {
    id: "TU",
    name: { en: "Test University", bn: "টেস্ট বিশ্ববিদ্যালয়" },
    profile: {
      ownership: "public",
      category: "general",
      admission_test: "own",
      established: 1950,
      helplines: [],
      sources: ["site"],
      accreditation: { body: "a key the form doesn't know" },
    },
    location: {
      division: "Dhaka",
      district: "Dhaka",
      address: { en: "Shahbag", bn: "শাহবাগ" },
      lat: 23.73,
      lng: 90.39,
      sources: ["site"],
    },
    units: [
      { id: "A", name: { en: "Science", bn: "বিজ্ঞান" }, session: "2026-27", seats: 1800, sources: ["site"] },
      { id: "B", name: { en: "Arts", bn: "কলা" }, session: "2026-27", sources: ["site"] },
    ],
    halls: { count: 20, sources: ["site"] },
    rankings: [],
    transport: [],
    sources: [
      { id: "site", title: "The university's site", url: "https://tu.example/", checked: "2026-12-01" },
    ],
  };
}

const CHANGES: GuideChange[] = [
  {
    id: 7,
    university_id: "TU",
    action: "update",
    by_uid: ADMIN.uid,
    by_username: "test admin",
    at: "2026-12-24T06:00:00Z",
    before_hash: "sha256:v0",
    after_hash: "sha256:v1",
  },
];

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    [`GET ${LIST}`]: json(200, ROWS),
    [`GET ${LIST}/TU`]: json(200, { doc: doc(), version: "sha256:v1", edited_by: null, edited_at: null }),
    "GET /api/v1/admin/guide/changes": json(200, CHANGES),
    ...routes,
  });
}

function codes(): string[] {
  const table = screen.getByRole("table", { name: "Universities" });
  return within(table)
    .getAllByRole("row")
    .slice(1)
    .map((r) => within(r).getAllByRole("cell")[0]?.textContent ?? "");
}

describe("the list", () => {
  it("shows every university with its type, division, units, oldest source check and last change", async () => {
    signedIn();
    renderApp("/guide");
    await screen.findByRole("table", { name: "Universities" });
    expect(codes()).toEqual(["TU", "PU", "NL"]);
    const pu = screen.getByRole("link", { name: "PU" }).closest("tr") as HTMLElement;
    expect(
      within(pu)
        .getAllByRole("cell")
        .map((c) => c.textContent),
    ).toEqual([
      "PU",
      "Private Instituteপ্রাইভেট ইনস্টিটিউট",
      "PrivateEngineering",
      "Chattogram",
      "0",
      "10 Jan 2025",
      "Edited 24 Dec, 12:00",
    ]);
    expect(screen.getByRole("link", { name: "TU" })).toHaveAttribute("href", "/guide/TU");
    expect(screen.getByText("3 universities")).toBeInTheDocument();
  });

  it("filters by search, ownership, type, division and stale sources, kept in the address", async () => {
    signedIn();
    renderApp("/guide");
    const user = userEvent.setup();
    await screen.findByRole("table", { name: "Universities" });

    await user.type(screen.getByRole("searchbox", { name: "Search" }), "প্রাইভেট");
    expect(codes()).toEqual(["PU"]);
    await user.clear(screen.getByRole("searchbox", { name: "Search" }));

    await user.selectOptions(screen.getByRole("combobox", { name: "Public or private" }), "public");
    expect(codes()).toEqual(["TU", "NL"]);
    await user.selectOptions(screen.getByRole("combobox", { name: "Division" }), "Dhaka");
    expect(codes()).toEqual(["TU"]);
    expect(screen.getByText("1 of 3 universities")).toBeInTheDocument();

    await user.click(screen.getByRole("button", { name: "Clear filters" }));
    expect(codes()).toEqual(["TU", "PU", "NL"]);

    await user.selectOptions(screen.getByRole("combobox", { name: "Type" }), "engineering");
    expect(codes()).toEqual(["PU"]);
    await user.selectOptions(screen.getByRole("combobox", { name: "Type" }), "");
    // a year without a check, or no readable check date at all
    await user.selectOptions(screen.getByRole("combobox", { name: "Sources" }), "1y");
    expect(codes()).toEqual(["PU", "NL"]);
  });

  it("opens with the filters in the address and says when nothing matches", async () => {
    signedIn();
    renderApp("/guide?q=zzz");
    expect(await screen.findByText("No university matches.")).toBeInTheDocument();
    expect(screen.getByRole("searchbox", { name: "Search" })).toHaveValue("zzz");
  });

  it("ends the session when the account can't edit the guide", async () => {
    signedIn({
      [`GET ${LIST}`]: envelope(403, "not_guide_admin", "This Campus365 account can't edit the guide."),
    });
    renderApp("/guide");
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });

  it("lists recent changes with who and when", async () => {
    const { calls } = signedIn();
    renderApp("/guide/changes");
    const table = await screen.findByRole("table", { name: "Changes" });
    expect(
      within(table)
        .getAllByRole("cell")
        .map((c) => c.textContent),
    ).toEqual(["24 Dec, 12:00", "TU", "Edited", "test admin"]);
    expect(calls.find((c) => c.path === "/api/v1/admin/guide/changes")?.search).toBe("?limit=100");
  });
});

describe("editing a university", () => {
  it("shows the stored document, saves the edit with its version, and keeps what the form doesn't know", async () => {
    const { calls } = signedIn({
      [`PUT ${LIST}/TU`]: json(200, { version: "sha256:v2", changed: true }),
    });
    renderApp("/guide/TU");
    const user = userEvent.setup();

    expect(await screen.findByRole("heading", { name: "Edit TU" })).toBeInTheDocument();
    expect(
      screen.getByText("As loaded from the content files; nobody has edited it in the console yet."),
    ).toBeInTheDocument();
    expect(screen.getByRole("textbox", { name: "Code (capital letters, e.g. DU)" })).toHaveAttribute(
      "readonly",
    );
    expect(screen.getByRole("textbox", { name: "Name, English" })).toHaveValue("Test University");
    expect(screen.getByRole("textbox", { name: "Name, বাংলা (Bangla)" })).toHaveValue("টেস্ট বিশ্ববিদ্যালয়");
    expect(screen.getByRole("textbox", { name: "Established (year)" })).toHaveValue("1950");
    expect(screen.getAllByText("Sources in this document: site").length).toBeGreaterThan(0);
    const history = screen.getByRole("table", { name: "Changes" });
    expect(within(history).getByText("test admin")).toBeInTheDocument();

    const unitA = screen.getByRole("group", { name: "Unit 1" });
    const seats = within(unitA).getByRole("textbox", { name: "Seats" });
    await user.clear(seats);
    await user.type(seats, "1850");
    await user.clear(screen.getByRole("textbox", { name: "Name, English" }));
    await user.type(screen.getByRole("textbox", { name: "Name, English" }), "Test University of Dhaka ");
    await user.click(screen.getByRole("button", { name: "Save" }));

    expect(await screen.findByText("TU saved. The app shows it on its next refresh.")).toBeInTheDocument();
    const put = calls.find((c) => c.method === "PUT");
    const expected = doc();
    expected["name"] = { en: "Test University of Dhaka", bn: "টেস্ট বিশ্ববিদ্যালয়" };
    ((expected["units"] as JsonObject[])[0] as JsonObject)["seats"] = 1850;
    expect(put?.body).toEqual({ doc: expected, version: "sha256:v1" });
    expect(put?.headers["authorization"]).toBe("Bearer test-token");
  });

  it("unchanged is said so", async () => {
    const { calls } = signedIn({ [`PUT ${LIST}/TU`]: json(200, { version: "sha256:v1", changed: false }) });
    renderApp("/guide/TU");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Save" }));
    expect(await screen.findByText("TU had no changes.")).toBeInTheDocument();
    expect(calls.find((c) => c.method === "PUT")?.body).toEqual({ doc: doc(), version: "sha256:v1" });
  });

  it("refuses a number it can't read and sends nothing", async () => {
    const { calls } = signedIn();
    renderApp("/guide/TU");
    const user = userEvent.setup();
    const seats = within(await screen.findByRole("group", { name: "Unit 1" })).getByRole("textbox", {
      name: "Seats",
    });
    await user.clear(seats);
    await user.type(seats, "about 1800");
    await user.click(screen.getByRole("button", { name: "Save" }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent(
      "Nothing was saved. These fields hold something that isn't a number or a date:",
    );
    expect(within(alert).getByText("Seats")).toBeInTheDocument();
    expect(calls.some((c) => c.method === "PUT")).toBe(false);
  });

  it("an unticked section isn't saved, and ticking it again brings it back", async () => {
    const { calls } = signedIn({ [`PUT ${LIST}/TU`]: json(200, { version: "sha256:v2", changed: true }) });
    renderApp("/guide/TU");
    const user = userEvent.setup();
    const halls = await screen.findByRole("checkbox", { name: "Halls" });
    expect(halls).toBeChecked();
    await user.click(halls);
    expect(screen.queryByRole("textbox", { name: "Number of halls" })).toBeNull();
    await user.click(halls);
    expect(screen.getByRole("textbox", { name: "Number of halls" })).toHaveValue("20");
    await user.click(halls);
    await user.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("TU saved. The app shows it on its next refresh.");
    const sent = (calls.find((c) => c.method === "PUT")?.body as { doc: JsonObject }).doc;
    expect("halls" in sent).toBe(false);
  });

  it("removes a unit and adds a source", async () => {
    const { calls } = signedIn({ [`PUT ${LIST}/TU`]: json(200, { version: "sha256:v2", changed: true }) });
    renderApp("/guide/TU");
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Remove unit 2" }));
    expect(screen.queryByRole("group", { name: "Unit 2" })).toBeNull();
    await user.click(screen.getByRole("button", { name: "Add source" }));
    const added = screen.getByRole("group", { name: "Source 2" });
    await user.type(within(added).getByRole("textbox", { name: "Id (e.g. wiki)" }), "ugc");
    expect(screen.getAllByText("Sources in this document: site, ugc").length).toBeGreaterThan(0);
    await user.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("TU saved. The app shows it on its next refresh.");
    const sent = (calls.find((c) => c.method === "PUT")?.body as { doc: JsonObject }).doc;
    expect((sent["units"] as JsonObject[]).map((u) => u["id"])).toEqual(["A"]);
    expect((sent["sources"] as JsonObject[]).map((s) => s["id"])).toEqual(["site", "ugc"]);
  });

  it("refuses a date the browser can't read, so a stored date is never dropped silently", async () => {
    const withDate = doc();
    ((withDate["units"] as JsonObject[])[0] as JsonObject)["exam_date"] = "2027-01-10";
    const { calls } = signedIn({
      [`GET ${LIST}/TU`]: json(200, {
        doc: withDate,
        version: "sha256:v1",
        edited_by: null,
        edited_at: null,
      }),
    });
    renderApp("/guide/TU");
    const user = userEvent.setup();
    const unit = await screen.findByRole("group", { name: "Unit 1" });
    const exam = within(unit).getByLabelText("Exam date");
    // what a browser reports for a half-typed date: an empty value and badInput
    Object.defineProperty(exam, "validity", { value: { badInput: true }, configurable: true });
    await user.click(screen.getByRole("button", { name: "Save" }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent(
      "Nothing was saved. These fields hold something that isn't a number or a date:",
    );
    expect(within(alert).getByText("Exam date")).toBeInTheDocument();
    expect(calls.some((c) => c.method === "PUT")).toBe(false);
  });

  it("a bad number in an unticked section doesn't stop the save, and the section isn't sent", async () => {
    const { calls } = signedIn({ [`PUT ${LIST}/TU`]: json(200, { version: "sha256:v2", changed: true }) });
    renderApp("/guide/TU");
    const user = userEvent.setup();
    const count = await screen.findByRole("textbox", { name: "Number of halls" });
    await user.clear(count);
    await user.type(count, "abc");
    await user.click(screen.getByRole("checkbox", { name: "Halls" }));
    await user.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("TU saved. The app shows it on its next refresh.");
    const sent = (calls.find((c) => c.method === "PUT")?.body as { doc: JsonObject }).doc;
    expect("halls" in sent).toBe(false);
  });

  it("there is no Refresh on an editor, so nothing replaces what is being typed", async () => {
    signedIn();
    renderApp("/guide/TU");
    await screen.findByRole("heading", { name: "Edit TU" });
    expect(screen.queryByRole("button", { name: "Refresh" })).toBeNull();
  });

  it("lists what course-service found wrong", async () => {
    signedIn({
      [`PUT ${LIST}/TU`]: envelope(422, "document_invalid", "The document isn't valid.", {
        problems: ["units.0.session: String should match pattern", "unknown source ids: ugc"],
      }),
    });
    renderApp("/guide/TU");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Save" }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent("Nothing was saved. Fix these, then save again:");
    expect(within(alert).getByText("unknown source ids: ugc")).toBeInTheDocument();
  });

  it("on a conflict, shows the edits as JSON and reloads the saved version", async () => {
    let version = "sha256:v1";
    const { calls } = signedIn({
      [`GET ${LIST}/TU`]: () => json(200, { doc: doc(), version, edited_by: null, edited_at: null }),
      [`PUT ${LIST}/TU`]: () => {
        version = "sha256:v9";
        return envelope(409, "edit_conflict", "Someone saved this university after you opened it.", {
          version: "sha256:v9",
        });
      },
    });
    renderApp("/guide/TU");
    const user = userEvent.setup();
    await user.type(await screen.findByRole("textbox", { name: "District" }), " North");
    await user.click(screen.getByRole("button", { name: "Save" }));
    const edits = await screen.findByRole("textbox", { name: "Your edits as JSON" });
    expect(JSON.parse((edits as HTMLTextAreaElement).value)["location"]["district"]).toBe("Dhaka North");
    await user.click(screen.getByRole("button", { name: "Reload the saved version" }));
    await waitFor(() => expect(screen.getByRole("textbox", { name: "District" })).toHaveValue("Dhaka"));
    expect(calls.filter((c) => c.method === "GET" && c.path === `${LIST}/TU`).length).toBeGreaterThanOrEqual(
      2,
    );
  });

  it("says when the university isn't there", async () => {
    signedIn({ [`GET ${LIST}/XX`]: envelope(404, "university_not_found", "No university XX.") });
    renderApp("/guide/XX");
    expect(await screen.findByText("No university XX.")).toBeInTheDocument();
  });
});

describe("after a save", () => {
  it("the list shows what was just added", async () => {
    let added = false;
    signedIn({
      [`GET ${LIST}`]: () =>
        json(200, added ? [...ROWS, row({ id: "NW", name: { en: "New", bn: "নতুন" } })] : ROWS),
      [`PUT ${LIST}/NW`]: () => {
        added = true;
        return json(200, { version: "sha256:n1", changed: true });
      },
    });
    renderApp("/guide");
    const user = userEvent.setup();
    await screen.findByRole("table", { name: "Universities" });
    await user.click(screen.getByRole("link", { name: "Add university" }));
    await user.type(await screen.findByRole("textbox", { name: "Code (capital letters, e.g. DU)" }), "NW");
    await user.click(screen.getByRole("button", { name: "Add to the guide" }));
    expect(await screen.findByText("NW saved. The app shows it on its next refresh.")).toBeInTheDocument();
    expect(await screen.findByRole("link", { name: "NW" })).toBeInTheDocument();
  });
});

describe("adding a university", () => {
  it("a code already in the guide is said so, and opens that university", async () => {
    signedIn({
      [`PUT ${LIST}/TU`]: envelope(409, "edit_conflict", "TU was changed since you opened it.", {
        version: "sha256:v1",
      }),
    });
    renderApp("/guide/new");
    const user = userEvent.setup();
    await user.type(await screen.findByRole("textbox", { name: "Code (capital letters, e.g. DU)" }), "TU");
    await user.click(screen.getByRole("button", { name: "Add to the guide" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "TU is already in the guide: open it to edit it instead.",
    );
    await user.click(screen.getByRole("button", { name: "Open the saved university" }));
    expect(await screen.findByRole("heading", { name: "Edit TU" })).toBeInTheDocument();
  });

  it("needs a valid code, then adds it with no version", async () => {
    const { calls } = signedIn({ [`PUT ${LIST}/NW`]: json(200, { version: "sha256:n1", changed: true }) });
    renderApp("/guide");
    const user = userEvent.setup();
    await user.click(await screen.findByRole("link", { name: "Add university" }));
    expect(await screen.findByRole("heading", { name: "Add a university" })).toBeInTheDocument();
    const code = screen.getByRole("textbox", { name: "Code (capital letters, e.g. DU)" });
    expect(code).not.toHaveAttribute("readonly");
    // a required choice starts on "(choose)"
    expect(screen.getByRole("combobox", { name: "Public or private" })).toHaveValue("");
    // "(choose)" can't be picked back for a required choice; "(not known)" can for an optional one
    const ownership = screen.getByRole("combobox", { name: "Public or private" });
    expect(within(ownership).getByRole("option", { name: "(choose)" })).toBeDisabled();
    const test = screen.getByRole("combobox", { name: "Admission test" });
    expect(within(test).getByRole("option", { name: "(not known)" })).toBeEnabled();

    await user.type(code, "nw");
    await user.click(screen.getByRole("button", { name: "Add to the guide" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("The code must be 2 to 16 capital letters");
    expect(calls.some((c) => c.method === "PUT")).toBe(false);

    await user.clear(code);
    await user.type(code, "NW");
    await user.type(screen.getByRole("textbox", { name: "Name, English" }), "New University");
    await user.selectOptions(screen.getByRole("combobox", { name: "Public or private" }), "private");
    await user.click(screen.getByRole("button", { name: "Add to the guide" }));
    expect(await screen.findByText("NW saved. The app shows it on its next refresh.")).toBeInTheDocument();
    const put = calls.find((c) => c.method === "PUT");
    expect(put?.path).toBe(`${LIST}/NW`);
    expect(put?.body).toEqual({
      doc: {
        id: "NW",
        name: { en: "New University", bn: "" },
        profile: { ownership: "private", helplines: [], sources: [] },
        units: [],
        rankings: [],
        transport: [],
        sources: [],
      },
      version: null,
    });
  });
});
