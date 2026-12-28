import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { AdminReport, AdminReportDetail } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";
const R1 = "aaaaaaaa-0000-4000-8000-000000000001";
const R2 = "aaaaaaaa-0000-4000-8000-000000000002";

function item(changes: Partial<AdminReport> = {}): AdminReport {
  return {
    report_id: R1,
    note_code: "DU_B_2023-24",
    release: "v1-2026-12-14",
    question_id: "q14",
    num: 14,
    subject_id: "bangla",
    reason: "wrong_answer",
    note: "Option C is the right answer; the key says B.",
    status: "open",
    created_at: "2026-12-25T06:00:00Z",
    updated_at: "2026-12-25T06:00:00Z",
    reporters: 3,
    done_by_username: null,
    done_at: null,
    ...changes,
  };
}

const LIST = {
  items: [
    item(),
    item({ report_id: R2, note_code: "DU_C_2025-26", num: 3, reason: "typo", note: null, reporters: 1 }),
  ],
};

function detail(
  changes: Partial<AdminReportDetail> = {},
  report: Partial<AdminReport> = {},
): AdminReportDetail {
  return {
    report: item(report),
    current_release: "v1-2026-12-14",
    question: {
      id: "q14",
      num: 14,
      subject: "bangla",
      stem: { html: "<p>Which is the <b>synonym</b> of <tex>x^2</tex>?</p>", latex_ok: true },
      svg: null,
      options: [
        { letter: "A", field: { html: "Alpha", latex_ok: true } },
        { letter: "B", field: { html: "Beta", latex_ok: true } },
        { letter: "C", field: { html: "Gamma", latex_ok: true } },
        { letter: "D", field: { html: "Delta", latex_ok: true } },
      ],
      answer: "B",
      explanation: { html: "Because beta.", latex_ok: true },
      held: false,
      bonus: false,
      bonus_reason: null,
    },
    answers: { attempts: 40, picked: { A: 5, B: 20, C: 12, D: 1 }, blank: 2, right: 20, wrong: 18 },
    ...changes,
  };
}

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/reports": json(200, LIST),
    [`GET /api/v1/admin/reports/${R1}`]: json(200, detail()),
    [`GET /api/v1/admin/reports/${R2}`]: json(200, detail({}, { report_id: R2, reason: "typo", note: null })),
    ...routes,
  });
}

describe("question reports", () => {
  it("lists the open queue and shows the first report's question as imported, with its key", async () => {
    const { calls } = signedIn();
    renderApp("/reports");
    const queue = await screen.findByRole("list", { name: "Reports" });
    const links = within(queue).getAllByRole("link");
    expect(links).toHaveLength(2);
    expect(links[0]).toHaveAttribute("aria-current", "true");
    expect(within(links[0] as HTMLElement).getByText("Wrong answer")).toBeInTheDocument();
    expect(within(links[0] as HTMLElement).getByText(/3 students reported it/)).toBeInTheDocument();
    expect(within(links[1] as HTMLElement).getByText("DU_C_2025-26 · Q3")).toBeInTheDocument();

    const article = await screen.findByRole("article");
    expect(
      within(article).getByText("DU_B_2023-24 · release v1-2026-12-14 · Question 14 · bangla"),
    ).toBeInTheDocument();
    const box = within(article).getByRole("region", { name: "The question as imported" });
    // the stored HTML is rendered as HTML (bold stays bold), maths as its LaTeX source
    expect(box.querySelector("b")).toHaveTextContent("synonym");
    expect(box.querySelector("tex")).toHaveTextContent("x^2");
    const options = within(within(box).getByRole("list", { name: "Options" })).getAllByRole("listitem");
    expect(options.map((o) => o.textContent)).toEqual([
      "AOption AAlpha",
      "BOption BBetaKey",
      "COption CGamma",
      "DOption DDelta",
    ]);
    expect(options[1]).toHaveClass("key");
    expect(within(article).getByText("Option C is the right answer; the key says B.")).toBeInTheDocument();
    expect(within(article).getByText(/attempts of this release have this question/)).toHaveTextContent(
      "40 attempts of this release have this question; 20 answered it right and 18 wrong.",
    );
    const picks = within(article).getByRole("table", { name: "How many picked each option" });
    const rows = within(picks).getAllByRole("row").slice(1);
    expect(rows.map((r) => r.textContent)).toEqual(["A5", "B Key20", "C12", "D1", "Blank2"]);
    expect(calls.find((c) => c.path === "/api/v1/admin/reports")?.search).toBe("?status=open");
  });

  it("a five-option question lists option E with its count and marks an E key (F105)", async () => {
    const base = detail();
    const five = detail({
      question: {
        ...base.question,
        options: [...base.question.options, { letter: "E", field: { html: "Epsilon", latex_ok: true } }],
        answer: "E",
      },
      answers: { attempts: 40, picked: { A: 5, B: 20, C: 12, D: 1, E: 0 }, blank: 2, right: 0, wrong: 38 },
    });
    signedIn({ [`GET /api/v1/admin/reports/${R1}`]: json(200, five) });
    renderApp("/reports");
    const article = await screen.findByRole("article");
    const picks = within(article).getByRole("table", { name: "How many picked each option" });
    const rows = within(picks).getAllByRole("row").slice(1);
    expect(rows.map((r) => r.textContent)).toEqual(["A5", "B20", "C12", "D1", "E Key0", "Blank2"]);
  });

  it("opens a picked report and keeps the filter in the address", async () => {
    signedIn();
    renderApp("/reports");
    const user = userEvent.setup();
    const queue = await screen.findByRole("list", { name: "Reports" });
    const second = within(queue).getAllByRole("link")[1] as HTMLElement;
    expect(second).toHaveAttribute("href", `/reports/${R2}`);
    await user.click(second);
    expect(await screen.findByRole("heading", { name: "Typo" })).toBeInTheDocument();
    expect(screen.getByText("No note: only the reason.")).toBeInTheDocument();
  });

  it("switches between open, done and all", async () => {
    const { calls } = signedIn();
    renderApp("/reports");
    const user = userEvent.setup();
    await screen.findByRole("list", { name: "Reports" });
    await user.click(screen.getByRole("button", { name: "Done" }));
    await waitFor(() => expect(calls.some((c) => c.search === "?status=done")).toBe(true));
    expect(screen.getByRole("button", { name: "Done" })).toHaveAttribute("aria-pressed", "true");
    const queue = await screen.findByRole("list", { name: "Reports" });
    expect(within(queue).getAllByRole("link")[0]).toHaveAttribute("href", `/reports/${R1}?status=done`);
  });

  it("a new filter starts at its first report, not the one open before", async () => {
    signedIn({
      "GET /api/v1/admin/reports": (call) =>
        json(200, call.search === "?status=done" ? { items: [LIST.items[1]] } : LIST),
    });
    renderApp(`/reports/${R1}`);
    const user = userEvent.setup();
    await screen.findByRole("heading", { name: "Wrong answer" });
    await user.click(screen.getByRole("button", { name: "Done" }));
    expect(await screen.findByRole("heading", { name: "Typo" })).toBeInTheDocument();
  });

  it("marks a report done and reloads the queue", async () => {
    let done = false;
    const { calls } = signedIn({
      [`POST /api/v1/admin/reports/${R1}/done`]: () => {
        done = true;
        return json(204);
      },
      [`GET /api/v1/admin/reports/${R1}`]: () =>
        json(
          200,
          done
            ? detail({}, { status: "done", done_by_username: "test admin", done_at: "2026-12-25T07:00:00Z" })
            : detail(),
        ),
    });
    renderApp(`/reports/${R1}`);
    const user = userEvent.setup();
    await user.click(await screen.findByRole("button", { name: "Mark done" }));
    expect(await screen.findByText("Marked done.")).toBeInTheDocument();
    const post = calls.find((c) => c.method === "POST");
    expect(post?.path).toBe(`/api/v1/admin/reports/${R1}/done`);
    expect(post?.headers["authorization"]).toBe("Bearer test-token");
    expect(await screen.findByText(/Done by test admin/)).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Mark done" })).not.toBeInTheDocument();
    expect(calls.filter((c) => c.path === "/api/v1/admin/reports").length).toBeGreaterThan(1);
  });

  it("says so when marking done fails, and keeps the report", async () => {
    signedIn({
      [`POST /api/v1/admin/reports/${R1}/done`]: envelope(
        503,
        "db_unavailable",
        "The database is unavailable; try again shortly.",
      ),
    });
    renderApp(`/reports/${R1}`);
    await userEvent.setup().click(await screen.findByRole("button", { name: "Mark done" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(
      "The database is unavailable; try again shortly.",
    );
    expect(screen.getByRole("button", { name: "Mark done" })).toBeEnabled();
  });

  it("a session that ended while marking done goes back to sign-in", async () => {
    signedIn({ [`POST /api/v1/admin/reports/${R1}/done`]: envelope(401, "auth_required", "Sign in again.") });
    renderApp(`/reports/${R1}`);
    await userEvent.setup().click(await screen.findByRole("button", { name: "Mark done" }));
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });

  it("renders a diagram and says when a formula stayed MathML", async () => {
    const base = detail();
    signedIn({
      [`GET /api/v1/admin/reports/${R1}`]: json(200, {
        ...base,
        question: {
          ...base.question,
          svg: '<svg viewBox="0 0 10 10"><circle cx="5" cy="5" r="2"></circle></svg>',
          stem: { html: "<p>See the diagram</p>", latex_ok: false },
        },
      }),
    });
    renderApp(`/reports/${R1}`);
    const box = await screen.findByRole("region", { name: "The question as imported" });
    expect(box.querySelector("svg circle")).not.toBeNull();
    expect(
      within(box).getByText("A formula is kept as MathML: it couldn't be converted"),
    ).toBeInTheDocument();
  });

  it("shows a bonus question's reason, and that held wins over a bonus reason", async () => {
    const base = detail();
    const bonus = {
      ...base.question,
      answer: null,
      bonus: true,
      bonus_reason: "Two options are right as printed",
    };
    signedIn({ [`GET /api/v1/admin/reports/${R1}`]: json(200, { ...base, question: bonus }) });
    const { unmount } = renderApp(`/reports/${R1}`);
    expect(await screen.findByText("Two options are right as printed")).toBeInTheDocument();
    expect(screen.getByText("Bonus")).toBeInTheDocument();
    unmount();

    signedIn({
      [`GET /api/v1/admin/reports/${R1}`]: json(200, {
        ...base,
        question: { ...bonus, bonus: false, held: true },
      }),
    });
    renderApp(`/reports/${R1}`);
    expect(await screen.findByText(/but held wins: it is never scored/)).toBeInTheDocument();
    expect(screen.queryByText("Bonus")).not.toBeInTheDocument();
  });

  it("signs out an admin who was taken off the list", async () => {
    signedIn({
      [`POST /api/v1/admin/reports/${R1}/done`]: envelope(403, "not_admin", "Not an admin."),
    });
    renderApp(`/reports/${R1}`);
    await userEvent.setup().click(await screen.findByRole("button", { name: "Mark done" }));
    expect(await screen.findByRole("button", { name: "Sign in" })).toBeInTheDocument();
  });

  it("warns when a newer release is live", async () => {
    signedIn({
      [`GET /api/v1/admin/reports/${R1}`]: json(200, detail({ current_release: "v2-2026-12-20" })),
    });
    renderApp(`/reports/${R1}`);
    expect(await screen.findByText(/Release v2-2026-12-20 is live now/)).toBeInTheDocument();
  });

  it("shows a held question without a key", async () => {
    const base = detail();
    signedIn({
      [`GET /api/v1/admin/reports/${R1}`]: json(200, {
        ...base,
        question: { ...base.question, answer: null, held: true },
        answers: { attempts: 0, picked: { A: 0, B: 0, C: 0, D: 0 }, blank: 0, right: 0, wrong: 0 },
      }),
    });
    renderApp(`/reports/${R1}`);
    expect(await screen.findByText("Held: shown as under review, never scored")).toBeInTheDocument();
    expect(screen.getByText("No key: a held or bonus question has none.")).toBeInTheDocument();
    expect(screen.queryByText("Key")).not.toBeInTheDocument();
    expect(screen.getByText("No attempt of this release has this question yet.")).toBeInTheDocument();
  });

  it("says when the queue is empty", async () => {
    signedIn({ "GET /api/v1/admin/reports": json(200, { items: [] }) });
    renderApp("/reports");
    expect(await screen.findByText("No open reports. Students' reports appear here.")).toBeInTheDocument();
    expect(screen.queryByRole("article")).not.toBeInTheDocument();
  });

  it("an unknown report says so", async () => {
    signedIn({ [`GET /api/v1/admin/reports/${R1}`]: envelope(404, "report_not_found", "No report.") });
    renderApp(`/reports/${R1}`);
    expect(await screen.findByRole("alert")).toHaveTextContent("No report.");
  });
});
