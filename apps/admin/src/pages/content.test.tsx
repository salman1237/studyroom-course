import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type {
  AdminCourse,
  AdminCourseDetail,
  ImportRunDetail,
  ImportRunItem,
  ImportRunPage,
  RankedList,
} from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";

function course(changes: Partial<AdminCourse> = {}): AdminCourse {
  return {
    id: "DU-B-bn",
    title: { en: "DU Unit-B, Bangla version", bn: "ঢাবি, B ইউনিট (বাংলা ভার্সন)" },
    university_code: "DU",
    unit_code: "B",
    language: "bn",
    is_demo: false,
    is_active: true,
    papers_live: 11,
    papers_hidden: 0,
    held_questions: 3,
    ...changes,
  };
}

const COURSES = {
  items: [
    course({
      id: "DU-A-bn",
      title: { en: "DU Unit-A (Science), Bangla version", bn: "ঢাবি ক ইউনিট" },
      is_demo: true,
    }),
    course(),
    course({
      id: "JU-H-bn",
      title: { en: "JU Unit-H", bn: "জাবি H ইউনিট" },
      papers_live: 0,
      papers_hidden: 2,
    }),
  ],
};

function runItem(changes: Partial<ImportRunItem> = {}): ImportRunItem {
  return {
    id: "aaaaaaaa-0000-4000-8000-000000000001",
    mode: "all",
    started_at: "2026-12-24T21:00:00Z",
    finished_at: "2026-12-24T21:40:00Z",
    sets_ok: 56,
    sets_failed: 70,
    sets_refused: 68,
    sets_errored: 2,
    aborted: null,
    withdrawal_refused: false,
    withdrawn: 1,
    planned: 126,
    started_by_username: null,
    started_from_console: false,
    ...changes,
  };
}

/** F089: a set's importer detail lines, none here. */
const NO_DETAIL = {
  twin_note_code: null,
  latex_fallbacks: [],
  html_removed: [],
  notes: [],
  regraded: 0,
  regrade_not_comparable: 0,
  regrade_failed: 0,
  regrade_reasons: [],
};

const RUNS: ImportRunPage = {
  items: [runItem()],
  page: 1,
  per_page: 20,
  total: 1,
  import_running: false,
};
const EMPTY_RANKED: RankedList = { source: "content/ranked/ranked_sets.json", grace_hours: 24, items: [] };

const DETAIL: AdminCourseDetail = {
  course: course(),
  papers: [
    {
      note_code: "DU_B_2025-26",
      academic_year: "2025-26",
      set_label: null,
      twin_note_code: null,
      status: "PUBLISHED",
      visible: true,
      ranked: false,
      releases: [
        {
          release: "r2",
          current: true,
          imported_at: "2026-12-24T21:05:00Z",
          total_questions: 60,
          duration_min: 45,
          negative_marking: "0.25",
          held: 2,
          bonus: 1,
          held_nums: [7, 31],
        },
        {
          release: "r1",
          current: false,
          imported_at: "2026-11-01T10:00:00Z",
          total_questions: 60,
          duration_min: 45,
          negative_marking: "0.25",
          held: 0,
          bonus: 0,
          held_nums: [],
        },
      ],
    },
    {
      note_code: "DU_B_2019-20",
      academic_year: "2019-20",
      set_label: "Set 1",
      twin_note_code: "DU_B_2019-20_EN",
      status: "WITHDRAWN",
      visible: false,
      ranked: true,
      releases: [],
    },
  ],
};

const RUN: ImportRunDetail = {
  run: runItem({ sets_ok: 1, sets_failed: 2, sets_refused: 1, sets_errored: 1 }),
  sets: [
    {
      note_code: "DU_B_2023-24",
      outcome: "unchanged",
      release: "abc",
      questions: 90,
      held: 0,
      bonus: 0,
      course_id: "DU-B-bn",
      error: null,
      error_kind: null,
      ...NO_DETAIL,
    },
    {
      note_code: "JU_H_2018-19_S1",
      outcome: "failed",
      release: null,
      questions: 0,
      held: 0,
      bonus: 0,
      course_id: null,
      error: "Question numbers are not 1…n in order",
      error_kind: "content",
      ...NO_DETAIL,
    },
    {
      note_code: "JU_H_2016-17_S1",
      outcome: "failed",
      release: null,
      questions: 0,
      held: 0,
      bonus: 0,
      course_id: null,
      error: "ERROR  JU_H_2016-17_S1: HTTP 503\nWHY    the question bank didn't answer\nFIX    nothing to do",
      error_kind: "fetch",
      ...NO_DETAIL,
    },
  ],
  error: null,
  import_running: false,
  withdrawal_error: null,
  withdrawn: [
    { note_code: "OLD_1", status: "WITHDRAWN" },
    { note_code: "OLD_2", status: "UNPUBLISHED" },
  ],
};

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/courses": json(200, COURSES),
    "GET /api/v1/admin/import-runs": json(200, RUNS),
    "GET /api/v1/admin/ranked": json(200, EMPTY_RANKED),
    ...routes,
  });
}

describe("courses & papers", () => {
  it("lists every course with its live papers, held questions and status, and counts each tab", async () => {
    const { calls } = signedIn();
    renderApp("/content");
    const table = await screen.findByRole("table");
    const rows = within(table).getAllByRole("row").slice(1);
    expect(rows).toHaveLength(3);
    expect(within(rows[0] as HTMLElement).getByText("Live · demo course")).toBeInTheDocument();
    const b = within(rows[1] as HTMLElement);
    expect(b.getByRole("link", { name: "DU Unit-B, Bangla version" })).toHaveAttribute(
      "href",
      "/content/courses/DU-B-bn",
    );
    expect(b.getByText("ঢাবি, B ইউনিট (বাংলা ভার্সন)")).toBeInTheDocument();
    expect(b.getByText("11")).toBeInTheDocument();
    expect(b.getByText("3")).toBeInTheDocument();
    const ju = within(rows[2] as HTMLElement);
    expect(ju.getByText("No live papers")).toBeInTheDocument();
    expect(ju.getByText("2 withdrawn")).toBeInTheDocument();
    const tabs = screen.getByRole("navigation", { name: "Courses and papers" });
    expect(within(tabs).getByRole("link", { name: /Courses\s*3/ })).toHaveAttribute("aria-current", "page");
    expect(within(tabs).getByRole("link", { name: /Import runs\s*1/ })).toBeInTheDocument();
    expect(within(tabs).getByRole("link", { name: /Ranked-only\s*0/ })).toBeInTheDocument();
    expect(calls.find((c) => c.path === "/api/v1/admin/courses")?.headers["authorization"]).toBe(
      "Bearer test-token",
    );
    // read-only: the page never sends anything but GETs to course-service
    expect(calls.every((c) => c.method === "GET")).toBe(true);
  });

  it("filters courses by name or id", async () => {
    signedIn();
    renderApp("/content");
    const user = userEvent.setup();
    const search = await screen.findByRole("searchbox", { name: "Search courses" });
    await user.type(search, "ju-h");
    expect(within(screen.getByRole("table")).getAllByRole("row")).toHaveLength(2);
    await user.clear(search);
    await user.type(search, "ক ইউনিট");
    expect(screen.getByRole("link", { name: "DU Unit-A (Science), Bangla version" })).toBeInTheDocument();
    await user.clear(search);
    await user.type(search, "nothing like it");
    expect(screen.getByText("No course matches “nothing like it”.")).toBeInTheDocument();
  });

  it("shows a course's papers with the current release, held question numbers and earlier releases", async () => {
    signedIn({ "GET /api/v1/admin/courses/DU-B-bn": json(200, DETAIL) });
    renderApp("/content/courses/DU-B-bn");
    expect(await screen.findByRole("heading", { name: "DU Unit-B, Bangla version" })).toBeInTheDocument();
    const rows = within(screen.getByRole("table")).getAllByRole("row").slice(1);
    const current = within(rows[0] as HTMLElement);
    expect(current.getByText("DU_B_2025-26")).toBeInTheDocument();
    expect(current.getByText("r2")).toBeInTheDocument();
    expect(current.getAllByText(/60 questions · 45 min · −0\.25 per wrong/)).toHaveLength(2); // current and earlier
    expect(current.getByText("Q7, Q31")).toBeInTheDocument();
    expect(current.getByText("1 earlier release")).toBeInTheDocument();
    expect(current.getByText("Live")).toBeInTheDocument();
    const old = within(rows[1] as HTMLElement);
    expect(old.getByText("Withdrawn")).toBeInTheDocument();
    expect(old.getByText("Ranked-only")).toBeInTheDocument();
    expect(old.getByText(/2019-20 · Set 1 · twin DU_B_2019-20_EN/)).toBeInTheDocument();
    expect(old.getByText("no current release")).toBeInTheDocument();
    // no editing anywhere: no text field, no save button
    expect(screen.queryByRole("textbox")).not.toBeInTheDocument();
    expect(screen.queryByRole("button", { name: /save|edit|delete/i })).not.toBeInTheDocument();
  });

  it("says when a course doesn't exist, and offers a retry", async () => {
    signedIn({
      "GET /api/v1/admin/courses/NOPE": envelope(404, "course_not_found", "No course has this id."),
    });
    renderApp("/content/courses/NOPE");
    expect(await screen.findByRole("alert")).toHaveTextContent("No course has this id.");
    expect(screen.getByRole("button", { name: "Try again" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "← All courses" })).toHaveAttribute("href", "/content");
  });

  it("lists import runs with refused and failed sets", async () => {
    signedIn();
    renderApp("/content/imports");
    const table = await screen.findByRole("table");
    const [row] = within(table).getAllByRole("row").slice(1);
    const r = within(row as HTMLElement);
    expect(r.getByRole("link", { name: "25 Dec, 03:00" })).toHaveAttribute(
      "href",
      "/content/imports/aaaaaaaa-0000-4000-8000-000000000001",
    );
    expect(r.getByText("Daily sync")).toBeInTheDocument();
    expect(r.getByText("56")).toBeInTheDocument();
    expect(r.getByText("68")).toBeInTheDocument();
    expect(r.getByText("Finished")).toBeInTheDocument();
    expect(screen.queryByRole("group", { name: "Pages" })).not.toBeInTheDocument();
  });

  it("pages through older runs", async () => {
    const { calls } = signedIn({
      "GET /api/v1/admin/import-runs": (call) => {
        const page = Number(new URLSearchParams(call.search).get("page"));
        return json(200, {
          items: [runItem({ id: `aaaaaaaa-0000-4000-8000-00000000000${page}`, sets_ok: page * 100 })],
          page,
          per_page: 20,
          total: 45,
        });
      },
    });
    renderApp("/content/imports");
    const user = userEvent.setup();
    const pager = await screen.findByRole("group", { name: "Pages" });
    expect(within(pager).getByText("Page 1 of 3")).toBeInTheDocument();
    expect(within(pager).getByRole("button", { name: "Newer" })).toBeDisabled();
    await user.click(within(pager).getByRole("button", { name: "Older" }));
    expect(within(pager).getByText("Page 2 of 3")).toBeInTheDocument();
    // page 2's own rows, fetched with page=2
    const run = await screen.findByRole("link", { name: "25 Dec, 03:00" });
    expect(within(run.closest("tr") as HTMLElement).getByText("200")).toBeInTheDocument();
    expect(
      calls.some((c) => c.path === "/api/v1/admin/import-runs" && c.search === "?page=2&per_page=20"),
    ).toBe(true);
    // a run opened from page 2 goes back to page 2
    expect(run).toHaveAttribute("href", "/content/imports/aaaaaaaa-0000-4000-8000-000000000002?page=2");
  });

  it("a run opened from page 2 links back to page 2", async () => {
    signedIn({ [`GET /api/v1/admin/import-runs/${RUN.run.id}`]: json(200, RUN) });
    renderApp(`/content/imports/${RUN.run.id}?page=2`);
    expect(await screen.findByRole("link", { name: "← All import runs" })).toHaveAttribute(
      "href",
      "/content/imports?page=2",
    );
  });

  it("Refresh reloads the course that is open", async () => {
    const { calls } = signedIn({ "GET /api/v1/admin/courses/DU-B-bn": json(200, DETAIL) });
    renderApp("/content/courses/DU-B-bn");
    await screen.findByRole("heading", { name: "DU Unit-B, Bangla version" });
    const before = calls.filter((c) => c.path === "/api/v1/admin/courses/DU-B-bn").length;
    await userEvent.setup().click(screen.getByRole("button", { name: "Refresh" }));
    // the course stays on screen while it reloads (no blank "Loading…")
    expect(screen.getByRole("heading", { name: "DU Unit-B, Bangla version" })).toBeInTheDocument();
    expect(screen.queryByText("Loading the course…")).not.toBeInTheDocument();
    await waitFor(() =>
      expect(calls.filter((c) => c.path === "/api/v1/admin/courses/DU-B-bn").length).toBeGreaterThan(before),
    );
  });

  it("shows a run's sets that weren't imported and why, then every set", async () => {
    signedIn({ [`GET /api/v1/admin/import-runs/${RUN.run.id}`]: json(200, RUN) });
    renderApp(`/content/imports/${RUN.run.id}`);
    expect(await screen.findByRole("heading", { name: "Daily sync, 25 Dec, 03:00" })).toBeInTheDocument();
    expect(
      screen.getByText(/1 imported · 2 not imported \(1 refused by the checks, 1 failed\)/),
    ).toBeInTheDocument();
    let rows = within(screen.getByRole("table")).getAllByRole("row").slice(1);
    expect(rows).toHaveLength(2);
    const refused = within(rows[0] as HTMLElement);
    expect(refused.getByText("Refused")).toBeInTheDocument();
    expect(refused.getByText("Question numbers are not 1…n in order")).toBeInTheDocument();
    const failed = within(rows[1] as HTMLElement);
    expect(failed.getByText("Failed")).toBeInTheDocument();
    const lines = failed.getByText(/HTTP 503/);
    // the importer's ERROR / WHY / FIX lines stay lines
    expect(lines.textContent).toBe(
      "ERROR  JU_H_2016-17_S1: HTTP 503\nWHY    the question bank didn't answer\nFIX    nothing to do\nKind: fetch. The next sync tries it again.",
    );
    await userEvent.setup().click(screen.getByRole("button", { name: "All sets (3)" }));
    rows = within(screen.getByRole("table")).getAllByRole("row").slice(1);
    expect(rows).toHaveLength(3);
    expect(within(rows[0] as HTMLElement).getByText("Same release as last sync")).toBeInTheDocument();
    // within the "hidden as withdrawn" line: the importer log below names them too (F089)
    const hidden = within(screen.getByText(/Hidden as withdrawn by the question bank/));
    expect(hidden.getByText("OLD_1")).toBeInTheDocument();
    expect(hidden.getByText(/OLD_2/).parentElement).toHaveTextContent("OLD_2 (UNPUBLISHED)");
  });

  it("warns about a run that stopped early or refused a mass withdrawal", async () => {
    const run = { ...RUN, run: runItem({ aborted: "OperationalError", withdrawal_refused: true }) };
    signedIn({ [`GET /api/v1/admin/import-runs/${RUN.run.id}`]: json(200, run) });
    renderApp(`/content/imports/${RUN.run.id}`);
    expect(await screen.findByText(/The run stopped early \(OperationalError\)/)).toBeInTheDocument();
    expect(screen.getByText(/would have hidden too many papers as withdrawn/)).toBeInTheDocument();
    expect(screen.getAllByText("Stopped early").length).toBeGreaterThan(0);
  });

  it("tells a run that is still going from one that died unfinished", async () => {
    const recent = new Date(Date.now() - 60 * 60 * 1000).toISOString();
    const old = new Date(Date.now() - 7 * 60 * 60 * 1000).toISOString();
    signedIn({
      "GET /api/v1/admin/import-runs": json(200, {
        ...RUNS,
        items: [
          runItem({ id: "aaaaaaaa-0000-4000-8000-000000000002", started_at: recent, finished_at: null }),
          runItem({ id: "aaaaaaaa-0000-4000-8000-000000000003", started_at: old, finished_at: null }),
        ],
        total: 2,
        import_running: true, // an import holds the lock: the newest unfinished run is the one going (F088)
      }),
    });
    renderApp("/content/imports");
    const rows = within(await screen.findByRole("table"))
      .getAllByRole("row")
      .slice(1);
    expect(within(rows[0] as HTMLElement).getByText("Running")).toBeInTheDocument();
    expect(within(rows[1] as HTMLElement).getByText("Didn't finish")).toBeInTheDocument();
  });

  it("shows no run as going while nothing holds the import lock, however recent (F088)", async () => {
    const recent = new Date(Date.now() - 60 * 1000).toISOString();
    signedIn({
      "GET /api/v1/admin/import-runs": json(200, {
        ...RUNS,
        items: [
          runItem({ id: "aaaaaaaa-0000-4000-8000-000000000002", started_at: recent, finished_at: null }),
        ],
        total: 1,
        import_running: false,
      }),
    });
    renderApp("/content/imports");
    const rows = within(await screen.findByRole("table"))
      .getAllByRole("row")
      .slice(1);
    expect(within(rows[0] as HTMLElement).getByText("Didn't finish")).toBeInTheDocument();
  });

  it("keeps the Courses tab on for a course's page", async () => {
    signedIn({ "GET /api/v1/admin/courses/DU-B-bn": json(200, DETAIL) });
    renderApp("/content/courses/DU-B-bn");
    const tabs = await screen.findByRole("navigation", { name: "Courses and papers" });
    expect(within(tabs).getByRole("link", { name: /^Courses/ })).toHaveAttribute("aria-current", "page");
    expect(within(tabs).getByRole("link", { name: /^Import runs/ })).not.toHaveAttribute("aria-current");
  });

  it("explains an empty ranked list and lists ranked papers", async () => {
    signedIn();
    renderApp("/content/ranked");
    expect(await screen.findByRole("heading", { name: "No ranked-only papers yet" })).toBeInTheDocument();
    expect(screen.getByText("content/ranked/ranked_sets.json")).toBeInTheDocument();
  });

  it("marks a listed paper that was never imported", async () => {
    signedIn({
      "GET /api/v1/admin/ranked": json(200, {
        ...EMPTY_RANKED,
        items: [
          {
            note_code: "DU_A_2026-27_BN",
            stored: true,
            course_id: "DU-A-bn",
            status: "PUBLISHED",
            twin_note_code: null,
            twin_stored: false,
            twin_status: null,
          },
          {
            note_code: "NEW_1",
            stored: false,
            course_id: null,
            status: null,
            twin_note_code: null,
            twin_stored: false,
            twin_status: null,
          },
          {
            note_code: "DU_A_2025-26",
            stored: false,
            course_id: null,
            status: null,
            twin_note_code: "DU_A_2025-26_EN",
            twin_stored: true,
            twin_status: "PUBLISHED",
          },
        ],
      }),
    });
    renderApp("/content/ranked");
    const rows = within(await screen.findByRole("table"))
      .getAllByRole("row")
      .slice(1);
    expect(within(rows[0] as HTMLElement).getByText("Stored")).toBeInTheDocument();
    expect(within(rows[1] as HTMLElement).getByText("Not imported yet")).toBeInTheDocument();
    const twin = within(rows[2] as HTMLElement);
    expect(twin.getByText("Taken as its twin")).toBeInTheDocument();
    expect(twin.getByText("DU_A_2025-26_EN")).toBeInTheDocument();
  });

  it("keeps the courses on screen when a refresh fails", async () => {
    let fail = false;
    signedIn({
      "GET /api/v1/admin/courses": () =>
        fail ? envelope(503, "db_unavailable", "The database is down.") : json(200, COURSES),
    });
    renderApp("/content");
    await screen.findByRole("table");
    fail = true;
    await userEvent.setup().click(screen.getByRole("button", { name: "Refresh" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("The database is down.");
    expect(screen.getByRole("table")).toBeInTheDocument();
  });
});
