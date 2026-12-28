import { screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type {
  AdminCourseDetail,
  ImportRunDetail,
  ImportRunItem,
  ImportSetResult,
  PaperImport,
  PaperImportPage,
} from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";
const RUN_ID = "aaaaaaaa-0000-4000-8000-000000000001";
const OLDER_ID = "aaaaaaaa-0000-4000-8000-000000000002";

function runItem(changes: Partial<ImportRunItem> = {}): ImportRunItem {
  return {
    id: RUN_ID,
    mode: "all",
    started_at: "2026-12-24T21:00:00Z",
    finished_at: "2026-12-24T21:40:00Z",
    sets_ok: 2,
    sets_failed: 1,
    sets_refused: 1,
    sets_errored: 0,
    aborted: null,
    withdrawal_refused: false,
    withdrawn: 1,
    planned: 3,
    started_by_username: null,
    started_from_console: false,
    ...changes,
  };
}

function set(changes: Partial<ImportSetResult> = {}): ImportSetResult {
  return {
    note_code: "DU_B_2025-26",
    outcome: "new_release",
    release: "r2",
    questions: 60,
    held: 2,
    bonus: 1,
    course_id: "DU-B-bn",
    error: null,
    error_kind: null,
    twin_note_code: "DU_B_2025-26_EN",
    latex_fallbacks: [],
    html_removed: [],
    notes: [],
    regraded: 0,
    regrade_not_comparable: 0,
    regrade_failed: 0,
    regrade_reasons: [],
    ...changes,
  };
}

const CLEAN = set({ note_code: "DU_A_2024-25", outcome: "unchanged", release: "r9", twin_note_code: null });
const CLEANED = set({
  latex_fallbacks: [{ question_id: "Q12", field: "option_b", detail: "mfenced not supported" }],
  html_removed: [{ question_id: "Q40", field: "text", detail: "span, font" }],
  notes: ["questions sorted by number: the page lists them out of order"],
  regraded: 3,
  regrade_not_comparable: 1,
  regrade_reasons: ["r1 → r2: an answered question was reworded"],
});
const REFUSED = set({
  note_code: "JU_H_2018-19_S1",
  outcome: "failed",
  release: null,
  questions: 0,
  held: 0,
  bonus: 0,
  course_id: null,
  twin_note_code: null,
  error:
    "ERROR  JU_H_2018-19_S1: Q62 and Q77\nWHY    the answer is not A, B, C or D\nFIX    tell the question bank",
  error_kind: "content",
});

function detail(changes: Partial<ImportRunDetail> = {}): ImportRunDetail {
  return {
    run: runItem(),
    sets: [CLEAN, CLEANED, REFUSED],
    withdrawn: [{ note_code: "OLD_1", status: "WITHDRAWN" }],
    error: null,
    import_running: false,
    withdrawal_error: null,
    ...changes,
  };
}

function history(items: PaperImport[], changes: Partial<PaperImportPage> = {}): PaperImportPage {
  return { note_code: "DU_B_2025-26", items, page: 1, per_page: 20, total: items.length, ...changes };
}

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/courses": json(200, { items: [] }),
    "GET /api/v1/admin/import-runs": json(200, {
      items: [runItem()],
      page: 1,
      per_page: 20,
      total: 1,
      import_running: false,
    }),
    "GET /api/v1/admin/ranked": json(200, {
      source: "content/ranked/ranked_sets.json",
      grace_hours: 24,
      items: [],
    }),
    [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(200, detail()),
    ...routes,
  });
}

function logEntries(): HTMLElement[] {
  return within(screen.getByRole("list", { name: "Importer log" })).getAllByRole("listitem");
}

describe("importer log on a run's page", () => {
  it("shows everything the importer printed, set by set", async () => {
    signedIn();
    renderApp(`/content/imports/${RUN_ID}`);
    expect(await screen.findByRole("heading", { name: "Importer log" })).toBeInTheDocument();
    const entries = logEntries();
    expect(entries).toHaveLength(5); // 3 sets, 1 withdrawn, the summary

    const cleaned = entries[1] as HTMLElement;
    expect(cleaned).toHaveTextContent(
      "DU_B_2025-26 new_release r2 60 questions (2 held, 1 bonus) maths fallbacks 1, html removed in 1 field(s) " +
        "course DU-B-bn, twin DU_B_2025-26_EN re-graded 3 attempt(s), not comparable 1, failed 0",
    );
    expect(
      within(cleaned).getByText("maths fallback Q12 option_b: mfenced not supported"),
    ).toBeInTheDocument();
    expect(within(cleaned).getByText("html removed Q40 text: span, font")).toBeInTheDocument();
    expect(
      within(cleaned).getByText("note questions sorted by number: the page lists them out of order"),
    ).toBeInTheDocument(); // F102
    expect(
      within(cleaned).getByText("not re-graded r1 → r2: an answered question was reworded"),
    ).toBeInTheDocument();

    const refused = entries[2] as HTMLElement;
    expect(refused).toHaveTextContent("JU_H_2018-19_S1 FAILED");
    // the ERROR / WHY / FIX lines stay lines
    expect(within(refused).getByText(/^ERROR\s+JU_H_2018-19_S1/).textContent).toBe(REFUSED.error);

    expect(entries[3]).toHaveTextContent(
      "withdrawn OLD_1 (catalogue status WITHDRAWN; hidden, attempts kept)",
    );
    expect(entries[4]).toHaveTextContent("2 of 3 set(s) imported; 1 failed");
  });

  it("finds a set by its note code", async () => {
    signedIn();
    renderApp(`/content/imports/${RUN_ID}`);
    const search = await screen.findByRole("searchbox", { name: "Find a set" });
    await userEvent.setup().type(search, "ju_h");
    expect(logEntries()).toHaveLength(1);
    expect(logEntries()[0]).toHaveTextContent("JU_H_2018-19_S1 FAILED");
    expect(screen.getByText("1 of 3 sets")).toBeInTheDocument();
    await userEvent.setup().type(search, "zzz");
    expect(screen.getByText("No set in this log matches.")).toBeInTheDocument();
  });

  it("shows problems only: not imported, maths left as MathML, HTML removed, attempts not re-graded", async () => {
    signedIn();
    renderApp(`/content/imports/${RUN_ID}`);
    const box = await screen.findByRole("checkbox", { name: "Problems only (2)" });
    await userEvent.setup().click(box);
    const shown = logEntries().map((e) => e.textContent ?? "");
    expect(shown).toHaveLength(2); // the two sets with problems: no withdrawn line, no summary
    expect(shown[0]).toMatch(/^DU_B_2025-26/);
    expect(shown[1]).toMatch(/^JU_H_2018-19_S1/);
    expect(shown.join("\n")).not.toContain("DU_A_2024-25");
    expect(screen.getByText("2 of 3 sets")).toBeInTheDocument();
  });

  it("says why the run refused to withdraw papers", async () => {
    const why = "ERROR  withdrawal refused: 9 of 12\nWHY    likely a truncated catalogue\nFIX    look";
    signedIn({
      [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(
        200,
        detail({ run: runItem({ withdrawal_refused: true }), withdrawal_error: why }),
      ),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    expect((await screen.findByText(/^ERROR\s+withdrawal refused/)).textContent).toBe(why);
  });

  it("problems only keeps a refused withdrawal's ERROR / WHY / FIX when every set imported cleanly", async () => {
    const why = "ERROR  withdrawal refused: 9 of 12\nWHY    likely a truncated catalogue\nFIX    look";
    signedIn({
      [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(
        200,
        detail({
          run: runItem({ withdrawal_refused: true }),
          sets: [CLEAN],
          withdrawn: [],
          withdrawal_error: why,
        }),
      ),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    await userEvent.setup().click(await screen.findByRole("checkbox", { name: "Problems only (1)" }));
    expect(screen.queryByText("No set in this log matches.")).not.toBeInTheDocument();
    expect(screen.getByText(/^ERROR\s+withdrawal refused/).textContent).toBe(why);
    await userEvent.setup().type(screen.getByRole("searchbox", { name: "Find a set" }), "zzz");
    expect(screen.getByText(/^ERROR\s+withdrawal refused/)).toBeInTheDocument(); // the run's, not a set's
  });

  it("a run with no sets still shows its refused withdrawal", async () => {
    const why = "ERROR  withdrawal refused\nWHY    an empty catalogue\nFIX    look";
    signedIn({
      [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(
        200,
        detail({
          run: runItem({ withdrawal_refused: true }),
          sets: [],
          withdrawn: [],
          withdrawal_error: why,
        }),
      ),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    expect((await screen.findByText(/^ERROR\s+withdrawal refused/)).textContent).toBe(why);
    expect(screen.queryByText("This run logged no sets.")).not.toBeInTheDocument();
  });

  it("says when a set was stored but its bundle file wasn't written, as the importer does", async () => {
    const stored = set({ error: "ERROR  could not write the bundle file", error_kind: "file" });
    signedIn({
      [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(200, detail({ sets: [stored], withdrawn: [] })),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    await screen.findByRole("heading", { name: "Importer log" });
    expect(logEntries()[0]).toHaveTextContent(
      "DU_B_2025-26 FAILED r2 new_release in the DB, file not written",
    );
  });

  it("links a set to its history only when the code has a history page", async () => {
    const odd = set({
      note_code: "bad key/2024",
      outcome: "failed",
      error: "ERROR  catalogue entry",
      error_kind: "content",
    });
    signedIn({
      [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(200, detail({ sets: [CLEAN, odd], withdrawn: [] })),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    await screen.findByRole("heading", { name: "Importer log" });
    const [clean, bad] = logEntries() as [HTMLElement, HTMLElement];
    expect(within(clean).getByRole("link", { name: "DU_A_2024-25" })).toHaveAttribute(
      "href",
      "/content/papers/DU_A_2024-25",
    );
    expect(within(bad).queryByRole("link")).not.toBeInTheDocument();
    expect(bad).toHaveTextContent("bad key/2024 FAILED");
  });

  it("a run that logged no sets says so", async () => {
    signedIn({ [`GET /api/v1/admin/import-runs/${RUN_ID}`]: json(200, detail({ sets: [], withdrawn: [] })) });
    renderApp(`/content/imports/${RUN_ID}`);
    expect(await screen.findByText("This run logged no sets.")).toBeInTheDocument();
  });
});

describe("a paper's import history", () => {
  const items: PaperImport[] = [
    {
      run: runItem({ started_from_console: true, started_by_username: "test admin" }),
      set: CLEANED,
      withdrawn: null,
    },
    {
      run: runItem({ id: OLDER_ID, started_at: "2026-12-20T21:00:00Z", finished_at: "2026-12-20T21:30:00Z" }),
      set: null,
      withdrawn: { note_code: "DU_B_2025-26", status: "WITHDRAWN" },
    },
  ];

  it("opens from the log and lists every run that tried or withdrew the paper", async () => {
    const { calls } = signedIn({
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": json(200, history(items)),
    });
    renderApp(`/content/imports/${RUN_ID}`);
    await screen.findByRole("heading", { name: "Importer log" });
    const entry = logEntries()[1] as HTMLElement;
    await userEvent.setup().click(within(entry).getByRole("link", { name: "DU_B_2025-26" }));

    expect(await screen.findByRole("heading", { name: "Import history · DU_B_2025-26" })).toBeInTheDocument();
    expect(calls.some((c) => c.path === "/api/v1/admin/papers/DU_B_2025-26/imports")).toBe(true);
    expect(screen.getByRole("link", { name: /^Import runs/ })).toHaveAttribute("aria-current", "page");
    const rows = within(screen.getByRole("table")).getAllByRole("row").slice(1);
    const newest = within(rows[0] as HTMLElement);
    expect(newest.getByText("Import now")).toBeInTheDocument();
    expect(newest.getByText("by test admin")).toBeInTheDocument();
    expect(newest.getByText("New release")).toBeInTheDocument();
    expect(newest.getByText(/maths fallback\s+Q12 option_b/)).toBeInTheDocument();
    const older = within(rows[1] as HTMLElement);
    expect(older.getByText("Withdrawn")).toBeInTheDocument();
    expect(older.getByText(/Hidden as withdrawn \(catalogue status WITHDRAWN\)/)).toBeInTheDocument();
    expect(older.getByRole("link")).toHaveAttribute("href", `/content/imports/${OLDER_ID}`);
  });

  it("opens from a course's paper", async () => {
    const course: AdminCourseDetail = {
      course: {
        id: "DU-B-bn",
        title: { en: "DU Unit-B", bn: "ঢাবি খ ইউনিট" },
        university_code: "DU",
        unit_code: "B",
        language: "bn",
        is_demo: false,
        is_active: true,
        papers_live: 1,
        papers_hidden: 0,
        held_questions: 0,
      },
      papers: [
        {
          note_code: "DU_B_2025-26",
          academic_year: "2025-26",
          set_label: null,
          twin_note_code: null,
          status: "PUBLISHED",
          visible: true,
          ranked: false,
          releases: [],
        },
      ],
    };
    signedIn({
      "GET /api/v1/admin/courses/DU-B-bn": json(200, course),
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": json(200, history(items)),
    });
    renderApp("/content/courses/DU-B-bn");
    await userEvent
      .setup()
      .click(await screen.findByRole("link", { name: "Import history of DU_B_2025-26" }));
    expect(await screen.findByRole("heading", { name: "Import history · DU_B_2025-26" })).toBeInTheDocument();
  });

  it("pages through a long history", async () => {
    const { calls } = signedIn({
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": json(200, history(items, { total: 45 })),
    });
    renderApp("/content/papers/DU_B_2025-26");
    expect(await screen.findByText("Page 1 of 3")).toBeInTheDocument();
    await userEvent.setup().click(screen.getByRole("button", { name: "Older" }));
    expect(await screen.findByText("Page 2 of 3")).toBeInTheDocument();
    expect(
      calls.some(
        (c) => c.path === "/api/v1/admin/papers/DU_B_2025-26/imports" && c.search === "?page=2&per_page=20",
      ),
    ).toBe(true);
  });

  it("a page past the end says so and goes back to the newest", async () => {
    signedIn({
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": (call) =>
        json(200, history(call.search.startsWith("?page=5") ? [] : items, { total: 2 })),
    });
    renderApp("/content/papers/DU_B_2025-26?page=5");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Go to the newest" }));
    expect(await screen.findByRole("table")).toBeInTheDocument();
  });

  it("a paper no run tried says so", async () => {
    signedIn({
      "GET /api/v1/admin/papers/NEW_X_2026-27/imports": json(
        200,
        history([], { note_code: "NEW_X_2026-27" }),
      ),
    });
    renderApp("/content/papers/NEW_X_2026-27");
    expect(await screen.findByText("No import run has tried this paper yet.")).toBeInTheDocument();
  });

  it("shows the server's message when the history can't be read", async () => {
    signedIn({
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": envelope(
        503,
        "db_unavailable",
        "The database didn't answer.",
      ),
    });
    renderApp("/content/papers/DU_B_2025-26");
    expect(await screen.findByRole("alert")).toHaveTextContent("The database didn't answer.");
    expect(screen.getByRole("button", { name: "Try again" })).toBeInTheDocument();
  });

  it("a session that ended goes back to sign-in", async () => {
    signedIn({
      "GET /api/v1/admin/papers/DU_B_2025-26/imports": envelope(401, "token_invalid", "Rejected."),
    });
    renderApp("/content/papers/DU_B_2025-26");
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });
});
