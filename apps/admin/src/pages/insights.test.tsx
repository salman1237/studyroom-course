import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";

import type { QuestionInsight, QuestionInsights } from "../api/client";
import { ADMIN, fakeApi, json, READY } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";

const field = (html: string) => ({ html, latex_ok: true });

const HARD: QuestionInsight = {
  question: {
    source: "papers",
    id: "q12",
    note_code: "JU_D_2021-22_S2",
    num: 12,
    subject: "higher_math",
    chapter: null,
    passage: null,
    stem: field("What is <b>2 + 2</b>?"),
    svg: null,
    options: ["A", "B", "C", "D"].map((letter) => ({
      letter: letter as "A",
      field: field(`${letter} text`),
    })),
    right: ["B"],
    verified: true,
  },
  students: 40,
  correct: 9,
  accuracy: "22.5",
  picked: { A: 25, B: 9, D: 6 },
  top_wrong: "A",
};

function listed(changes: Partial<QuestionInsights> = {}): QuestionInsights {
  return {
    items: [HARD],
    page: 1,
    per_page: 10,
    total: 1,
    subjects: ["higher_math", "physics"],
    universities: ["DU", "JU"],
    ...changes,
  };
}

function signedIn(routes: Parameters<typeof fakeApi>[0] = {}) {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
  return fakeApi({
    ...READY,
    "GET /api/v1/admin/me": json(200, ADMIN),
    "GET /api/v1/admin/insights/questions": json(200, listed()),
    ...routes,
  });
}

describe("question insights", () => {
  it("shows the hardest question with its key, what was chosen and the wrong option chosen most", async () => {
    signedIn();
    renderApp("/insights");
    const card = await screen.findByRole("article", { name: "JU_D_2021-22_S2 · Q12" });
    expect(card).toHaveTextContent("22.5% right · 9 of 40 students · wrong option chosen most: A");
    expect(card).toHaveTextContent("Higher math");
    const rows = within(card).getAllByRole("row");
    expect(rows.map((r) => r.textContent)).toEqual([
      "AA text25 (63%)",
      "B RightB text9 (23%)",
      "CC text0 (0%)",
      "DD text6 (15%)",
    ]);
  });

  it("asks again for each choice, from the first page, and keeps it in the address", async () => {
    const { calls } = signedIn();
    renderApp("/insights?page=3");
    const user = userEvent.setup();
    await screen.findByRole("option", { name: "Physics" });
    const asked = () => calls.filter((c) => c.path === "/api/v1/admin/insights/questions").at(-1)?.search;
    expect(asked()).toBe("?source=papers&order=hardest&at_least=5&page=3&per_page=10");
    await user.selectOptions(screen.getByLabelText("Subject"), "physics");
    await waitFor(() =>
      expect(asked()).toBe("?source=papers&order=hardest&subject=physics&at_least=5&page=1&per_page=10"),
    );
    await user.selectOptions(screen.getByLabelText("University"), "JU");
    await waitFor(() => expect(asked()).toContain("university=JU"));
    await user.selectOptions(screen.getByLabelText("Show first"), "easiest");
    await waitFor(() => expect(asked()).toContain("order=easiest"));
    await user.selectOptions(screen.getByLabelText("From"), "bank");
    await waitFor(() => expect(asked()).toContain("source=bank"));
    expect(asked()).not.toMatch(/subject=|university=/); // the bank's are its own
  });

  it("says when nothing was answered by so many, and shows a filter in force that the list doesn't have", async () => {
    signedIn({
      "GET /api/v1/admin/insights/questions": json(200, listed({ items: [], total: 0, subjects: [] })),
    });
    renderApp("/insights?subject=physics");
    expect(
      await screen.findByText(
        "No question like this has been answered by 5 students yet. Ask for fewer students to see more.",
      ),
    ).toBeInTheDocument();
    expect(screen.getByLabelText("Subject")).toHaveDisplayValue("Physics");
  });

  it("shows the passage and the diagram a question needs", async () => {
    const question = {
      ...HARD.question,
      passage: field("Read this first."),
      svg: '<svg viewBox="0 0 1 1"><title>A triangle</title></svg>',
    };
    signedIn({
      "GET /api/v1/admin/insights/questions": json(200, listed({ items: [{ ...HARD, question }] })),
    });
    renderApp("/insights");
    expect(await screen.findByText("Read this first.")).toBeInTheDocument();
    expect(screen.getByText("A triangle")).toBeInTheDocument();
  });

  it("never leaves an older list under newer choices when the next one fails", async () => {
    signedIn({
      "GET /api/v1/admin/insights/questions": (call) =>
        call.search.includes("order=easiest") ? "network" : json(200, listed()),
    });
    renderApp("/insights");
    const user = userEvent.setup();
    await screen.findByRole("article");
    await user.selectOptions(screen.getByLabelText("Show first"), "easiest");
    expect(await screen.findByRole("button", { name: "Try again" })).toBeInTheDocument();
    expect(screen.queryByRole("article")).not.toBeInTheDocument();
  });

  it("ends the session for someone who isn't an admin any more", async () => {
    signedIn({
      "GET /api/v1/admin/insights/questions": json(403, {
        error: { code: "not_admin", message: "Not an admin.", details: {} },
      }),
    });
    renderApp("/insights");
    expect(await screen.findByLabelText("Password")).toBeInTheDocument();
  });

  it("marks a bank question whose answer is not verified", async () => {
    const question = {
      ...HARD.question,
      source: "bank" as const,
      note_code: null,
      num: null,
      verified: false,
    };
    signedIn({
      "GET /api/v1/admin/insights/questions": json(
        200,
        listed({ items: [{ ...HARD, question }], total: 25 }),
      ),
    });
    renderApp("/insights?source=bank");
    const card = await screen.findByRole("article", { name: "q12" });
    expect(within(card).getByText("Answer not verified")).toBeInTheDocument();
    expect(screen.getByText("Page 1 of 3")).toBeInTheDocument();
  });

  it("offers a retry when it fails", async () => {
    signedIn({
      "GET /api/v1/admin/insights/questions": json(503, {
        error: { code: "db_unavailable", message: "The database is unavailable.", details: {} },
      }),
    });
    renderApp("/insights");
    expect(await screen.findByRole("button", { name: "Try again" })).toBeInTheDocument();
  });
});
