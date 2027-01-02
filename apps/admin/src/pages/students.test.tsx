import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { DeletionRecord, StudentDetail, StudentItem } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY, STUDENT_UID } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";
const OTHER_UID = "33333333-3333-4333-8333-333333333333";
const DU_B = { id: "DU-B-bn", title: { en: "DU Unit B (Bangla)", bn: "ঢাবি খ ইউনিট" } };

function item(changes: Partial<StudentItem> = {}): StudentItem {
  return {
    uid: STUDENT_UID,
    username: "rahim_01",
    first_seen_at: "2026-12-20T04:00:00Z",
    last_seen_at: "2026-12-25T06:00:00Z",
    attempts: { mock: 3, practice: 2, drill: 5, ranked: 1 },
    courses: [DU_B],
    ...changes,
  };
}

const PAGE = {
  items: [
    item(),
    item({ uid: OTHER_UID, username: "karim", attempts: { mock: 0, practice: 0, drill: 1, ranked: 0 } }),
  ],
  page: 1,
  per_page: 20,
  total: 2,
};

function detail(changes: Partial<StudentDetail> = {}): StudentDetail {
  return {
    uid: STUDENT_UID,
    username: "rahim_01",
    first_seen_at: "2026-12-20T04:00:00Z",
    last_seen_at: "2026-12-25T06:00:00Z",
    staff: false,
    attempts: { mock: 3, practice: 2, drill: 5, ranked: 1 },
    courses: [
      {
        course: DU_B,
        progress: {
          course_id: "DU-B-bn",
          mock_count: 4,
          readiness: 62,
          readiness_inputs: { accuracy: "58.3", coverage: "21.0", minutes_last_7_days: 140 },
          by_subject: [],
          sets: [],
        },
      },
    ],
    performance: {
      answered: 1240,
      right: 806,
      accuracy: "65.0",
      unverified: 17,
      minutes: 930,
      mocks: { count: 4, average: "58.3", best: "68.1" },
      drills: 5,
      bank_practices: 12,
      active_days: 9,
      days: [{ day: "2026-12-25", answered: 90 }],
      by_subject: [
        { subject: "higher_math", answered: 700, right: 490, accuracy: "70.0" },
        { subject: "physics", answered: 540, right: 316, accuracy: "58.5" },
      ],
      xp: 1512,
    },
    recent_attempts: [
      {
        attempt_id: "aaaaaaaa-0000-4000-8000-000000000001",
        note_code: "DU_B_2025-26",
        release: "v2-2026-12-20",
        course_id: "DU-B-bn",
        mode: "mock",
        started_at: "2026-12-25T05:00:00Z",
        submitted_at: "2026-12-25T05:40:00Z",
        mark: "61.25",
        percent: "68.1",
        counts: { right: 66, wrong: 19, blank: 3, bonus: 1, held: 1 },
        corrected: true,
      },
      {
        attempt_id: "aaaaaaaa-0000-4000-8000-000000000002",
        note_code: "DU_B_2024-25",
        release: "v1-2026-12-14",
        course_id: "DU-B-bn",
        mode: "drill",
        started_at: "2026-12-24T05:00:00Z",
        submitted_at: "2026-12-24T05:10:00Z",
        mark: null,
        percent: null,
        counts: { right: 7, wrong: 3, blank: 0, bonus: 0, held: 0 },
        corrected: false,
      },
    ],
    reports: { open: 1, total: 2 },
    ranked: 1,
    ...changes,
  };
}

const RECORD: DeletionRecord = {
  id: "dddddddd-0000-4000-8000-000000000001",
  uid_hash: "0123456789abcdef",
  by_uid: ADMIN.uid,
  by_username: ADMIN.username,
  at: "2026-12-25T07:00:00Z",
  attempts: 11,
  reports: 2,
  ranked: 1,
};

const NO_DELETIONS = { items: [], page: 1, per_page: 20, total: 0 };

const NO_MISTAKES = { items: [], page: 1, per_page: 5, total: 0 };

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/students": json(200, PAGE),
    [`GET /api/v1/admin/students/${STUDENT_UID}`]: json(200, detail()),
    [`GET /api/v1/admin/insights/students/${STUDENT_UID}/questions`]: json(200, NO_MISTAKES),
    "GET /api/v1/admin/deletions": json(200, NO_DELETIONS),
    "GET /api/v1/admin/account-deletions": json(200, { items: [], page: 1, per_page: 20, total: 0 }),
    ...routes,
  });
}

describe("students list", () => {
  it("lists students with their courses and attempts, without email, name or phone", async () => {
    signedIn();
    renderApp("/students");

    const table = await screen.findByRole("table", { name: "Students" });
    const rows = within(table).getAllByRole("row");
    expect(rows).toHaveLength(3);
    const first = rows[1] as HTMLElement;
    expect(within(first).getByRole("link", { name: "rahim_01" })).toHaveAttribute(
      "href",
      `/students/${STUDENT_UID}`,
    );
    expect(within(first).getByText("uid 22222222…")).toBeInTheDocument();
    expect(within(first).getByText("DU-B-bn")).toBeInTheDocument();
    expect(
      within(first)
        .getAllByRole("cell")
        .map((c) => c.textContent),
    ).toEqual(["rahim_01 uid 22222222…", "DU-B-bn", "4", "5", "25 Dec, 12:00"]); // mocks with graded ranked mocks
    expect(screen.getByText("2 students, most recently seen first")).toBeInTheDocument();
    expect(
      screen.getByText("Pick a student to see their courses, attempts and progress."),
    ).toBeInTheDocument();
    expect(document.body.textContent?.toLowerCase()).not.toMatch(/e-?mail address|phone number/);
  });

  it("searches by username, keeps the search in the address and clears it", async () => {
    const { calls } = signedIn();
    renderApp("/students");
    const user = userEvent.setup();
    await screen.findByRole("table", { name: "Students" });

    await user.type(screen.getByRole("searchbox", { name: "Search students" }), "  rahim ");
    await user.click(screen.getByRole("button", { name: "Search" }));

    await waitFor(() =>
      expect(
        calls.some((c) => c.path === "/api/v1/admin/students" && c.search === "?q=rahim&page=1&per_page=20"),
      ).toBe(true),
    );
    expect(await screen.findByText("2 students match")).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "rahim_01" })).toHaveAttribute(
      "href",
      `/students/${STUDENT_UID}?q=rahim`,
    );

    await user.click(screen.getByRole("button", { name: "Clear" }));
    await waitFor(() => expect(screen.getByRole("searchbox", { name: "Search students" })).toHaveValue(""));
    expect(await screen.findByText("2 students, most recently seen first")).toBeInTheDocument();
  });

  it("says when nothing matches, and when there are no students yet", async () => {
    signedIn({ "GET /api/v1/admin/students": json(200, { items: [], page: 1, per_page: 20, total: 0 }) });
    renderApp("/students?q=nobody");
    expect(
      await screen.findByText(
        'No student matches "nobody". Search by part of a username, or paste a whole uid.',
      ),
    ).toBeInTheDocument();
    expect(screen.getByRole("searchbox", { name: "Search students" })).toHaveValue("nobody");
  });

  it("says there are no students yet", async () => {
    signedIn({ "GET /api/v1/admin/students": json(200, { items: [], page: 1, per_page: 20, total: 0 }) });
    renderApp("/students");
    expect(
      await screen.findByText(
        "No students yet. A student appears here after their first attempt in the app.",
      ),
    ).toBeInTheDocument();
  });

  it("pages through many students", async () => {
    const { calls } = signedIn({
      "GET /api/v1/admin/students": (call) =>
        json(200, { ...PAGE, page: call.search.includes("page=2") ? 2 : 1, total: 45 }),
    });
    renderApp("/students");
    const user = userEvent.setup();
    expect(await screen.findByText("Page 1 of 3")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Previous" })).toBeDisabled();
    await user.click(screen.getByRole("button", { name: "Next" }));
    expect(await screen.findByText("Page 2 of 3")).toBeInTheDocument();
    expect(calls.some((c) => c.search === "?page=2&per_page=20")).toBe(true);
  });

  it("offers a retry when the list fails", async () => {
    let fail = true;
    signedIn({
      "GET /api/v1/admin/students": () =>
        fail
          ? envelope(503, "db_unavailable", "The database is unavailable; try again shortly.")
          : json(200, PAGE),
    });
    renderApp("/students");
    expect(await screen.findByText("The database is unavailable; try again shortly.")).toBeInTheDocument();
    fail = false;
    await userEvent.setup().click(screen.getByRole("button", { name: "Try again" }));
    expect(await screen.findByRole("table", { name: "Students" })).toBeInTheDocument();
  });

  it("ends the session on 403", async () => {
    signedIn({ "GET /api/v1/admin/students": envelope(403, "not_admin", "Not an admin.") });
    renderApp("/students");
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });
});

describe("one student", () => {
  it("shows their courses with the progress their app shows, and their latest attempts", async () => {
    signedIn();
    renderApp(`/students/${STUDENT_UID}`);

    expect(await screen.findByRole("heading", { name: "rahim_01" })).toBeInTheDocument();
    expect(screen.getByText(STUDENT_UID)).toBeInTheDocument();
    expect(screen.getByText("First seen 20 Dec, 10:00 · last seen 25 Dec, 12:00")).toBeInTheDocument();
    const course = screen.getByRole("region", { name: "DU Unit B (Bangla)" });
    expect(within(course).getByText("Readiness").nextSibling).toHaveTextContent("62");
    expect(within(course).getByText("Accuracy (last mocks)").nextSibling).toHaveTextContent("58.3%");
    expect(within(course).getByText("Coverage").nextSibling).toHaveTextContent("21.0%");
    expect(within(course).getByText("Minutes, last 7 days").nextSibling).toHaveTextContent("140");
    expect(
      within(screen.getByRole("article", { name: "rahim_01" })).getByText("Question reports").nextSibling,
    ).toHaveTextContent("2 (1 open)");

    const attempts = screen.getByRole("table", { name: "Recent attempts" });
    const [, mock, drill] = within(attempts).getAllByRole("row") as HTMLElement[];
    expect(within(mock as HTMLElement).getByText("61.25 (68.1%)")).toBeInTheDocument();
    expect(within(mock as HTMLElement).getByText("Re-marked")).toBeInTheDocument();
    expect(within(drill as HTMLElement).getByText("7 of 10 right")).toBeInTheDocument();
    expect(within(drill as HTMLElement).queryByText("Re-marked")).toBeNull();
    // the row of the open student is marked in the list
    const link = await screen.findByRole("link", { name: "rahim_01" });
    expect(link).toHaveAttribute("aria-current", "true");
  });

  it("shows their performance over mocks, drills and the question bank, by subject", async () => {
    signedIn();
    renderApp(`/students/${STUDENT_UID}`);
    const card = await screen.findByRole("region", { name: "Performance" });
    for (const [name, value] of [
      ["Questions answered", "1,257"],
      ["Accuracy", "65.0%"],
      ["Mock average / best", "58.3% / 68.1%"],
      ["Bank practices", "12"],
      ["Active days, last 30", "9"],
      ["XP", "1,512"],
    ] as const) {
      const label = within(card).getAllByText(name)[0] as HTMLElement;
      expect(label.parentElement).toHaveTextContent(value);
    }
    const rows = within(within(card).getByRole("table", { name: "Performance by subject" })).getAllByRole(
      "row",
    );
    expect(rows.map((r) => r.textContent)).toEqual([
      "SubjectAnsweredRightAccuracy",
      "Higher math70049070.0%",
      "Physics54031658.5%",
    ]);
  });

  it("lists the questions they get wrong, still wrong first, from papers or the bank", async () => {
    const field = (html: string) => ({ html, latex_ok: true });
    const question = {
      source: "papers",
      id: "q7",
      note_code: "DU_B_2025-26",
      num: 7,
      subject: "bangla",
      chapter: null,
      passage: null,
      stem: field("Which one?"),
      svg: null,
      options: [{ letter: "A", field: field("one") }],
      right: ["A"],
      verified: true,
    };
    const { calls } = signedIn({
      [`GET /api/v1/admin/insights/students/${STUDENT_UID}/questions`]: (call) =>
        json(
          200,
          call.search.includes("source=bank")
            ? NO_MISTAKES
            : {
                items: [{ question, wrong: 2, correct: 0, mastered: false, last_at: "2026-12-25T05:40:00Z" }],
                page: 1,
                per_page: 5,
                total: 1,
              },
        ),
    });
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();
    const card = await screen.findByRole("article", { name: "DU_B_2025-26 · Q7" });
    expect(card).toHaveTextContent("Wrong 2 times, right 0 times; last answered 25 Dec, 11:40 Still wrong");
    await user.selectOptions(screen.getByLabelText("From"), "bank");
    expect(await screen.findByText("No wrong answer here so far.")).toBeInTheDocument();
    expect(calls.at(-1)?.search).toBe("?source=bank&page=1&per_page=5");
  });

  it("shows a course no longer offered and a student with no username", async () => {
    signedIn({
      [`GET /api/v1/admin/students/${STUDENT_UID}`]: json(
        200,
        detail({
          username: null,
          staff: true,
          courses: [{ course: { id: "OLD-bn", title: null }, progress: null }],
        }),
      ),
    });
    renderApp(`/students/${STUDENT_UID}`);
    expect(await screen.findByRole("heading", { name: "No username" })).toBeInTheDocument();
    expect(screen.getByText("Staff")).toBeInTheDocument();
    expect(
      screen.getByText("This course is no longer offered. Its attempts are still listed below."),
    ).toBeInTheDocument();
  });

  it("says when the student isn't there", async () => {
    signedIn({
      [`GET /api/v1/admin/students/${STUDENT_UID}`]: envelope(
        404,
        "student_not_found",
        "No student with this uid.",
      ),
    });
    renderApp(`/students/${STUDENT_UID}`);
    expect(await screen.findByText("No student with this uid.")).toBeInTheDocument();
  });
});

describe("deleting a student's course data", () => {
  it("needs the username typed exactly, then deletes, records it and says what went", async () => {
    let deleted = false;
    const { calls } = signedIn({
      [`POST /api/v1/admin/students/${STUDENT_UID}/deletion`]: () => {
        deleted = true;
        return json(201, RECORD);
      },
      "GET /api/v1/admin/deletions": () =>
        json(200, deleted ? { items: [RECORD], page: 1, per_page: 20, total: 1 } : NO_DELETIONS),
    });
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();

    const danger = await screen.findByRole("region", { name: "Delete this student's course data" });
    expect(
      within(danger).getByText(
        /11 attempts with their answers, 2 question reports, 1 ranked mock record, 12 question-bank practices, their XP and the student record/,
      ),
    ).toBeInTheDocument();
    await user.click(within(danger).getByRole("button", { name: "Delete course data…" }));
    const input = within(danger).getByRole("textbox", { name: /Type the username to confirm/ });
    const confirm = within(danger).getByRole("button", { name: "Delete permanently" });
    expect(confirm).toBeDisabled();

    await user.type(input, "RAHIM_01");
    expect(confirm).toBeDisabled(); // exact, case and all
    await user.clear(input);
    await user.type(input, "rahim_01");
    expect(confirm).toBeEnabled();
    await user.click(confirm);

    expect(
      await screen.findByText(
        "Deleted rahim_01's course data: 11 attempts, 2 question reports and 1 ranked mock record.",
      ),
    ).toBeInTheDocument();
    const post = calls.find((c) => c.method === "POST");
    expect(post?.path).toBe(`/api/v1/admin/students/${STUDENT_UID}/deletion`);
    expect(post?.body).toEqual({ confirm: "rahim_01" });
    expect(post?.headers["authorization"]).toBe("Bearer test-token");
    // back on the list (it renders after the message, so wait for it), and the record is listed with who did it
    expect(
      await screen.findByText("Pick a student to see their courses, attempts and progress."),
    ).toBeInTheDocument();
    const log = await screen.findByRole("table", { name: "Deletions done" });
    expect(within(log).getByText("test admin")).toBeInTheDocument();
    expect(within(log).getByText("0123456789abcdef")).toBeInTheDocument();
  });

  it("Cancel closes it without deleting", async () => {
    const { calls } = signedIn();
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Delete course data…" }));
    await user.type(screen.getByRole("textbox", { name: /Type the username/ }), "rahim_01");
    await user.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.queryByRole("textbox", { name: /Type the username/ })).toBeNull();
    expect(calls.some((c) => c.method === "POST")).toBe(false);
  });

  it("a student without a username is confirmed by uid", async () => {
    signedIn({ [`GET /api/v1/admin/students/${STUDENT_UID}`]: json(200, detail({ username: null })) });
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Delete course data…" }));
    const input = screen.getByRole("textbox", { name: /Type the uid to confirm/ });
    await user.type(input, STUDENT_UID);
    expect(screen.getByRole("button", { name: "Delete permanently" })).toBeEnabled();
  });

  it("says when it was already deleted, and when it failed", async () => {
    let reply = envelope(404, "student_not_found", "No student with this uid: nothing to delete.");
    signedIn({ [`POST /api/v1/admin/students/${STUDENT_UID}/deletion`]: () => reply });
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Delete course data…" }));
    await user.type(screen.getByRole("textbox", { name: /Type the username/ }), "rahim_01");
    await user.click(screen.getByRole("button", { name: "Delete permanently" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "This student's course data is already gone: nothing was deleted now.",
    );

    reply = envelope(
      503,
      "db_unavailable",
      "The student's course data could not be deleted; try again shortly.",
    );
    await user.click(screen.getByRole("button", { name: "Delete permanently" }));
    await waitFor(() =>
      expect(screen.getByRole("alert")).toHaveTextContent(
        "The student's course data could not be deleted; try again shortly.",
      ),
    );
  });

  it("ends the session when the admin was signed out", async () => {
    signedIn({
      [`POST /api/v1/admin/students/${STUDENT_UID}/deletion`]: envelope(
        401,
        "auth_required",
        "Sign in again.",
      ),
    });
    renderApp(`/students/${STUDENT_UID}`);
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Delete course data…" }));
    await user.type(screen.getByRole("textbox", { name: /Type the username/ }), "rahim_01");
    await user.click(screen.getByRole("button", { name: "Delete permanently" }));
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });

  it("lists earlier deletions", async () => {
    signedIn({
      "GET /api/v1/admin/deletions": json(200, { items: [RECORD], page: 1, per_page: 20, total: 25 }),
    });
    renderApp("/students");
    const log = await screen.findByRole("table", { name: "Deletions done" });
    expect(
      within(log)
        .getAllByRole("cell")
        .map((c) => c.textContent),
    ).toEqual(["25 Dec, 13:00", "test admin", "11", "2", "1", "0123456789abcdef"]);
    expect(screen.getByText("The latest 1 of 25.")).toBeInTheDocument();
  });
});
