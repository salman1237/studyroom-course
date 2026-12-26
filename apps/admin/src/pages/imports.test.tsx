import { act, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { ImportRunDetail, ImportRunItem, ImportRunPage } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";
import { POLL_MS } from "./content/Imports";

const TOKEN_KEY = "admission-aid.admin.token";
const NEW_ID = "bbbbbbbb-0000-4000-8000-000000000009";

function run(changes: Partial<ImportRunItem> = {}): ImportRunItem {
  return {
    id: "aaaaaaaa-0000-4000-8000-000000000001",
    mode: "all",
    started_at: "2026-12-24T21:00:00Z",
    finished_at: "2026-12-24T21:40:00Z",
    sets_ok: 56,
    sets_failed: 2,
    sets_refused: 1,
    sets_errored: 1,
    aborted: null,
    withdrawal_refused: false,
    withdrawn: 0,
    planned: 58,
    started_by_username: null,
    started_from_console: false,
    ...changes,
  };
}

function page(...items: ImportRunItem[]): ImportRunPage {
  return { items, page: 1, per_page: 20, total: items.length, import_running: false };
}

function detail(item: ImportRunItem, changes: Partial<ImportRunDetail> = {}): ImportRunDetail {
  return {
    run: item,
    sets: [],
    withdrawn: [],
    error: null,
    import_running: false,
    withdrawal_error: null,
    ...changes,
  };
}

const NOW_ISO = () => new Date(Date.now() - 60 * 1000).toISOString();

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/courses": json(200, { items: [] }),
    "GET /api/v1/admin/import-runs": json(200, page(run())),
    "GET /api/v1/admin/ranked": json(200, {
      source: "content/ranked/ranked_sets.json",
      grace_hours: 24,
      items: [],
    }),
    ...routes,
  });
}

describe("Import now", () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it("starts an import, opens its run, and the run updates itself until it finishes", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const started = run({
      id: NEW_ID,
      started_at: NOW_ISO(),
      finished_at: null,
      sets_ok: 0,
      sets_failed: 0,
      sets_refused: null,
      sets_errored: null,
      planned: null,
      started_by_username: "test admin",
      started_from_console: true,
    });
    const halfway = { ...started, planned: 3, sets_ok: 1 };
    const finished = {
      ...halfway,
      sets_ok: 3,
      finished_at: new Date().toISOString(),
      sets_refused: 0,
      sets_errored: 0,
    };
    let stage: ImportRunItem = started;
    const { calls } = signedIn({
      "POST /api/v1/admin/import-runs": json(201, started),
      [`GET /api/v1/admin/import-runs/${NEW_ID}`]: () =>
        json(200, detail(stage, { import_running: stage.finished_at === null })),
    });
    renderApp("/content/imports");
    const user = userEvent.setup({ advanceTimers: (ms) => vi.advanceTimersByTime(ms) });
    await user.click(await screen.findByRole("button", { name: "Import now" }));

    expect(await screen.findByRole("heading", { name: /^Import now, / })).toBeInTheDocument();
    expect(screen.getByText("Started from the console by test admin")).toBeInTheDocument();
    expect(screen.getByText("Reading the question bank's catalogue…")).toBeInTheDocument();
    const post = calls.find((c) => c.method === "POST");
    expect(post?.path).toBe("/api/v1/admin/import-runs");
    expect(post?.headers["authorization"]).toBe("Bearer test-token");
    const listsBefore = calls.filter(
      (c) => c.path === "/api/v1/admin/import-runs" && c.method === "GET",
    ).length;

    stage = halfway;
    await act(async () => {
      await vi.advanceTimersByTimeAsync(POLL_MS);
    });
    expect(await screen.findByText("1 of 3 sets done")).toBeInTheDocument();
    expect(screen.getByRole("progressbar", { name: "Sets done" })).toHaveAttribute("value", "1");

    stage = finished;
    await act(async () => {
      await vi.advanceTimersByTimeAsync(POLL_MS);
    });
    expect(await screen.findByText("Finished")).toBeInTheDocument();
    expect(screen.queryByRole("progressbar")).not.toBeInTheDocument();
    // the lists are fetched again once it finishes (the tab's count, the runs table)
    await waitFor(() =>
      expect(
        calls.filter((c) => c.path === "/api/v1/admin/import-runs" && c.method === "GET").length,
      ).toBeGreaterThan(listsBefore),
    );
    // and it stops asking
    const asked = calls.filter((c) => c.path === `/api/v1/admin/import-runs/${NEW_ID}`).length;
    await act(async () => {
      await vi.advanceTimersByTimeAsync(POLL_MS * 3);
    });
    expect(calls.filter((c) => c.path === `/api/v1/admin/import-runs/${NEW_ID}`).length).toBe(asked);
  });

  it("can't be pressed while the server says an import holds the lock, and says why", async () => {
    signedIn({
      "GET /api/v1/admin/import-runs": json(200, {
        ...page(run({ started_at: NOW_ISO(), finished_at: null })),
        import_running: true,
      }),
    });
    renderApp("/content/imports");
    expect(await screen.findByText("An import is running.")).toBeInTheDocument();
    const button = screen.getByRole("button", { name: "Import now" });
    expect(button).toBeDisabled();
    expect(button).toHaveAccessibleDescription("An import is running.");
  });

  it("can be pressed when the newest run is unfinished but nothing holds the lock (a restart cut it)", async () => {
    signedIn({
      "GET /api/v1/admin/import-runs": json(200, page(run({ started_at: NOW_ISO(), finished_at: null }))),
    });
    renderApp("/content/imports");
    expect(await screen.findByText(/like the daily sync/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Import now" })).toBeEnabled();
  });

  it("says so when another import is already running, and stays on the list", async () => {
    signedIn({
      "POST /api/v1/admin/import-runs": envelope(409, "import_running", "An import is already running."),
    });
    renderApp("/content/imports");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Import now" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "An import is already running (the daily sync or another Import now). Wait for it to finish",
    );
    expect(screen.getByRole("heading", { name: "Import runs" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Import now" })).toBeEnabled();
  });

  it("shows the server's message when it can't start one", async () => {
    signedIn({
      "POST /api/v1/admin/import-runs": envelope(
        503,
        "db_unavailable",
        "The database didn't answer, so no import was started. Try again.",
      ),
    });
    renderApp("/content/imports");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Import now" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "The database didn't answer, so no import was started.",
    );
  });

  it("a session that ended goes back to sign-in", async () => {
    signedIn({ "POST /api/v1/admin/import-runs": envelope(401, "token_invalid", "Rejected.") });
    renderApp("/content/imports");
    await userEvent.setup().click(await screen.findByRole("button", { name: "Import now" }));
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });

  it("the list says which runs were started from the console, and by whom", async () => {
    signedIn({
      "GET /api/v1/admin/import-runs": json(
        200,
        page(run({ id: NEW_ID, started_from_console: true, started_by_username: "test admin" }), run()),
      ),
    });
    renderApp("/content/imports");
    const rows = within(await screen.findByRole("table"))
      .getAllByRole("row")
      .slice(1);
    expect(within(rows[0] as HTMLElement).getByText("Import now")).toBeInTheDocument();
    expect(within(rows[0] as HTMLElement).getByText("by test admin")).toBeInTheDocument();
    expect(within(rows[1] as HTMLElement).getByText("Daily sync")).toBeInTheDocument();
  });

  it("an unfinished run that nothing is importing says it didn't finish and isn't followed", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const dead = run({ started_at: NOW_ISO(), finished_at: null, planned: 58, sets_ok: 3, sets_failed: 0 });
    const { calls } = signedIn({ [`GET /api/v1/admin/import-runs/${dead.id}`]: json(200, detail(dead)) });
    renderApp(`/content/imports/${dead.id}`);
    expect(await screen.findByText(/this run stopped without finishing/)).toBeInTheDocument();
    expect(screen.queryByRole("progressbar")).not.toBeInTheDocument();
    const asked = calls.filter((c) => c.path === `/api/v1/admin/import-runs/${dead.id}`).length;
    await act(async () => {
      await vi.advanceTimersByTimeAsync(POLL_MS * 3);
    });
    expect(calls.filter((c) => c.path === `/api/v1/admin/import-runs/${dead.id}`).length).toBe(asked);
  });

  it("explains a run that a restart interrupted", async () => {
    const cut = run({ aborted: "Interrupted", sets_ok: 4, sets_failed: 0 });
    signedIn({ [`GET /api/v1/admin/import-runs/${cut.id}`]: json(200, detail(cut)) });
    renderApp(`/content/imports/${cut.id}`);
    expect(await screen.findByText(/course-service stopped during this run/)).toBeInTheDocument();
    expect(screen.getAllByText("Interrupted").length).toBeGreaterThan(0);
  });

  it("shows why a run stopped before its first set", async () => {
    const why = "ERROR  catalogue: no PUBLISHED set\nWHY    an outage\nFIX    retry later";
    const failed = run({ aborted: "CatalogError", sets_ok: 0, sets_failed: 0, planned: null });
    signedIn({ [`GET /api/v1/admin/import-runs/${failed.id}`]: json(200, detail(failed, { error: why })) });
    renderApp(`/content/imports/${failed.id}`);
    expect(
      await screen.findByText(/The run stopped before its first set \(CatalogError\)/),
    ).toBeInTheDocument();
    expect(screen.getByText(/no PUBLISHED set/).textContent).toBe(why);
  });
});
