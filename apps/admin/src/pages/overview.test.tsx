import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { AdminOverview, AttemptDay } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";
import { countFor, ticksFor } from "./overview/AttemptsChart";

const TOKEN_KEY = "admission-aid.admin.token";

function days(): AttemptDay[] {
  return Array.from({ length: 14 }, (_, i) => ({
    date: `2026-12-${String(12 + i).padStart(2, "0")}`,
    mock: 0,
    practice: 0,
    drill: 0,
    ranked: 0,
  }));
}

function overview(changes: Partial<AdminOverview> = {}): AdminOverview {
  const d = days().map((day, i) =>
    i === 13 ? { ...day, mock: 3, practice: 2, drill: 1 } : i === 12 ? { ...day, mock: 1 } : day,
  );
  return {
    generated_at: "2026-12-25T12:00:00Z",
    courses: { live: 11 },
    papers: { live: 56, hidden: 2 },
    students: { total: 1284, active_7d: 312 },
    reports: { open: 7 },
    account_deletions: { open: 0, oldest_at: null },
    attempts: { timezone: "Asia/Dhaka", days: d },
    imports: {
      last_run: {
        mode: "demo",
        started_at: "2026-12-25T11:00:00Z",
        finished_at: "2026-12-25T11:10:00Z",
        sets_ok: 4,
        sets_failed: 0,
        sets_refused: 0,
        sets_errored: 0,
        aborted: null,
        withdrawal_refused: false,
      },
      last_full_run: {
        mode: "all",
        started_at: "2026-12-24T21:00:00Z",
        finished_at: "2026-12-24T21:40:00Z",
        sets_ok: 56,
        sets_failed: 70,
        sets_refused: 68,
        sets_errored: 2,
        aborted: null,
        withdrawal_refused: false,
      },
      next_sync_at: "2026-12-25T21:00:00Z",
      sync_overdue: false,
    },
    ...changes,
  };
}

function fullRun(data: AdminOverview) {
  const run = data.imports.last_full_run;
  if (!run) throw new Error("the fixture has a full run");
  return run;
}

function signedIn(answer: Parameters<typeof fakeApi>[0][string]) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/overview": answer,
  });
}

describe("overview", () => {
  it("says when students wait for their account to be deleted, and nothing when none do", async () => {
    signedIn(json(200, overview({ account_deletions: { open: 2, oldest_at: "2026-12-20T04:00:00Z" } })));
    const { unmount } = renderApp();
    expect(await screen.findByText(/2 students asked for their accounts to be deleted/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Handle the requests →" })).toHaveAttribute("href", "/students");
    unmount();
    signedIn(json(200, overview()));
    renderApp();
    await screen.findByText("Open question reports");
    expect(screen.queryByText(/to be deleted/)).not.toBeInTheDocument();
  });

  it("shows every figure from course-service", async () => {
    const { calls } = signedIn(json(200, overview()));
    renderApp();

    expect(await screen.findByRole("heading", { name: "Good evening, test admin" })).toBeInTheDocument();
    expect(screen.getByText("Friday 25 December · Dhaka")).toBeInTheDocument();
    const tiles = within(screen.getByRole("region", { name: "Key figures" }));
    expect(tiles.getByText("11")).toBeInTheDocument();
    expect(tiles.getByText("56")).toBeInTheDocument();
    expect(tiles.getByText("2 hidden (withdrawn by the question bank)")).toBeInTheDocument();
    expect(tiles.getByText("1,284")).toBeInTheDocument();
    expect(tiles.getByText("312 seen in the last 7 days")).toBeInTheDocument();
    expect(tiles.getByText("7")).toBeInTheDocument();
    expect(tiles.getByRole("link", { name: "Review the queue →" })).toHaveAttribute("href", "/reports");

    const sync = within(screen.getByRole("region", { name: "Question bank sync" }));
    expect(sync.getByText(/of 126 published sets imported/)).toBeInTheDocument();
    expect(sync.getByRole("img")).toHaveAccessibleName("56 of 126 sets imported, 70 not imported");
    expect(
      sync.getByText(
        /70 not imported: 68 refused by the importer's checks, 2 failed \(fetch, storage, file or a bug/,
      ),
    ).toHaveTextContent("finished 25 Dec, 03:40");
    expect(sync.queryByText("Late")).not.toBeInTheDocument();
    expect(sync.getByText("Demo papers, finished 25 Dec, 17:10")).toBeInTheDocument();
    expect(sync.getByText("26 Dec, 03:00")).toBeInTheDocument(); // 21:00 UTC is 03:00 in Dhaka

    const overviewCall = calls.find((c) => c.path === "/api/v1/admin/overview");
    expect(overviewCall?.headers["authorization"]).toBe("Bearer test-token");
  });

  it("draws one column per day and filters by kind", async () => {
    signedIn(json(200, overview()));
    renderApp();
    const user = userEvent.setup();
    const columns = await screen.findAllByRole("button", { name: /^\d+ Dec: / });
    expect(columns).toHaveLength(14);
    expect(columns[13]).toHaveAccessibleName("25 Dec: 6 (3 mock, 2 practice, 1 drill, 0 ranked)");

    await user.click(screen.getByRole("button", { name: "Practice" }));
    expect(screen.getByRole("button", { name: "Practice" })).toHaveAttribute("aria-pressed", "true");
    expect(screen.getAllByRole("button", { name: /^\d+ Dec: / })[13]).toHaveAccessibleName(
      "25 Dec: 2 (3 mock, 2 practice, 1 drill, 0 ranked)",
    );

    await user.click(screen.getByRole("button", { name: "Ranked" }));
    expect(screen.getByText("No ranked handed in these 14 days.")).toBeInTheDocument();
  });

  it("shows a column's numbers on focus", async () => {
    signedIn(json(200, overview()));
    renderApp();
    const columns = await screen.findAllByRole("button", { name: /^\d+ Dec: / });
    const column = columns[12];
    if (!column) throw new Error("no column for 24 Dec");
    column.focus();
    const tip = await screen.findByRole("tooltip");
    expect(tip).toHaveTextContent("1");
    expect(tip).toHaveTextContent("24 Dec");
    expect(tip).toHaveTextContent("1 mock, 0 practice, 0 drill, 0 ranked");
    expect(column).toHaveAttribute("aria-describedby", tip.id);
  });

  it("has a table view with every number", async () => {
    signedIn(json(200, overview()));
    renderApp();
    await userEvent.setup().click(await screen.findByRole("button", { name: "Show table" }));
    const table = screen.getByRole("table", { name: "Attempts handed in per day" });
    const rows = within(table).getAllByRole("row");
    expect(rows).toHaveLength(15);
    expect(rows[0]).toHaveTextContent("DayMocksPracticeDrillsRankedAll");
    expect(rows[14]).toHaveTextContent("25 Dec3210" + "6");
    expect(screen.getByRole("button", { name: "Show chart" })).toHaveAttribute("aria-pressed", "true");
  });

  it("says when no daily sync has finished and when a run is still going", async () => {
    signedIn(
      json(
        200,
        overview({
          imports: {
            last_run: {
              mode: "all",
              started_at: "2026-12-25T11:55:00Z",
              finished_at: null,
              sets_ok: 0,
              sets_failed: 0,
              sets_refused: null,
              sets_errored: null,
              aborted: null,
              withdrawal_refused: false,
            },
            last_full_run: null,
            next_sync_at: "2026-12-25T21:00:00Z",
            sync_overdue: false,
          },
        }),
      ),
    );
    renderApp();
    expect(await screen.findByText("No daily sync has finished yet.")).toBeInTheDocument();
    expect(screen.getByText("Daily sync, running since 25 Dec, 17:55")).toBeInTheDocument();
  });

  it("an error keeps the page and retries", async () => {
    let up = false;
    signedIn(() => (up ? json(200, overview()) : envelope(500, "internal_error", "Something broke.")));
    renderApp();
    expect(await screen.findByRole("alert")).toHaveTextContent("Something broke.");
    up = true;
    await userEvent.setup().click(screen.getByRole("button", { name: "Try again" }));
    expect(await screen.findByRole("region", { name: "Key figures" })).toBeInTheDocument();
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("says when the daily sync is late", async () => {
    const data = overview();
    signedIn(json(200, { ...data, imports: { ...data.imports, sync_overdue: true } }));
    renderApp();
    const sync = within(await screen.findByRole("region", { name: "Question bank sync" }));
    expect(sync.getByText("Late")).toBeInTheDocument();
    expect(sync.getByText(/No daily sync has finished since the last scheduled time/)).toBeInTheDocument();
  });

  it("an aborted run gives no total of published sets", async () => {
    const data = overview();
    const full = { ...fullRun(data), aborted: "OperationalError", sets_ok: 20, sets_failed: 1 };
    signedIn(json(200, { ...data, imports: { ...data.imports, last_full_run: full } }));
    renderApp();
    const sync = within(await screen.findByRole("region", { name: "Question bank sync" }));
    expect(sync.getByText(/sets imported before the run stopped early, after 21/)).toBeInTheDocument();
    expect(sync.queryByText(/published sets imported/)).not.toBeInTheDocument();
    expect(sync.getByText(/stopped early \(OperationalError\)/)).toHaveTextContent("later sets not tried");
  });

  it("a refused withdrawal asks for a human", async () => {
    const data = overview();
    const full = { ...fullRun(data), withdrawal_refused: true };
    signedIn(json(200, { ...data, imports: { ...data.imports, last_full_run: full } }));
    renderApp();
    const sync = within(await screen.findByRole("region", { name: "Question bank sync" }));
    expect(sync.getByText("Check")).toBeInTheDocument();
    expect(sync.getByText(/would have hidden too many papers as withdrawn/)).toBeInTheDocument();
  });

  it("a run recorded without reasons isn't split into refused and failed", async () => {
    const data = overview();
    const full = { ...fullRun(data), sets_refused: null, sets_errored: null };
    signedIn(json(200, { ...data, imports: { ...data.imports, last_full_run: full } }));
    renderApp();
    expect(await screen.findByText(/70 not imported \(refused or failed\)/)).toBeInTheDocument();
  });

  it("Escape closes a column's tooltip", async () => {
    signedIn(json(200, overview()));
    renderApp();
    const user = userEvent.setup();
    const columns = await screen.findAllByRole("button", { name: /^\d+ Dec: / });
    const column = columns[13];
    if (!column) throw new Error("no column for 25 Dec");
    column.focus();
    expect(await screen.findByRole("tooltip")).toBeInTheDocument();
    await user.keyboard("{Escape}");
    expect(screen.queryByRole("tooltip")).not.toBeInTheDocument();
    expect(column).toHaveFocus();
  });

  it("Escape also closes a tooltip opened by hovering", async () => {
    signedIn(json(200, overview()));
    renderApp();
    const user = userEvent.setup();
    const columns = await screen.findAllByRole("button", { name: /^\d+ Dec: / });
    const column = columns[12];
    if (!column) throw new Error("no column for 24 Dec");
    await user.hover(column);
    expect(await screen.findByRole("tooltip")).toBeInTheDocument();
    await user.keyboard("{Escape}");
    expect(screen.queryByRole("tooltip")).not.toBeInTheDocument();
  });

  it("an account taken off the admin list is told so", async () => {
    signedIn(envelope(403, "not_admin", "Not an admin.", { uid: ADMIN.uid }));
    renderApp();
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "This account is no longer on the admin list.",
    );
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
  });

  it("an ended session returns to sign-in", async () => {
    signedIn(envelope(401, "auth_invalid", "Sign in again."));
    renderApp();
    await waitFor(() =>
      expect(screen.getByRole("heading", { name: "Sign in with Campus365" })).toBeInTheDocument(),
    );
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
  });
});

describe("chart scale", () => {
  it("uses clean ticks from zero", () => {
    expect(ticksFor(0)).toEqual([0, 1]);
    expect(ticksFor(3)).toEqual([0, 1, 2, 3]);
    expect(ticksFor(6)).toEqual([0, 2, 4, 6]);
    expect(ticksFor(17)).toEqual([0, 5, 10, 15, 20]);
    expect(ticksFor(1234)).toEqual([0, 500, 1000, 1500]);
  });

  it("adds every kind for all", () => {
    const day = { date: "2026-12-25", mock: 3, practice: 2, drill: 1, ranked: 4 };
    expect(countFor(day, "all")).toBe(10);
    expect(countFor(day, "ranked")).toBe(4);
  });
});
