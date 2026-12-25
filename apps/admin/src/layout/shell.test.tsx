import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import { ADMIN, fakeApi, json } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";

function signedIn() {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
}

describe("console layout", () => {
  it("each sidebar link opens its section, marked as current", async () => {
    signedIn();
    fakeApi({
      "GET /api/v1/admin/me": json(200, ADMIN),
      "GET /api/v1/health/ready": json(200, { status: "ok", database: "ok" }),
    });
    renderApp();
    const user = userEvent.setup();
    await screen.findByRole("heading", { name: "Overview" });

    // a section not built yet (University guide, F086) says so instead of showing made-up figures
    await user.click(screen.getByRole("link", { name: "University guide" }));
    expect(screen.getByRole("heading", { name: "University guide" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "University guide" })).toHaveAttribute("aria-current", "page");
    expect(screen.getByRole("link", { name: "Overview" })).not.toHaveAttribute("aria-current");
    expect(screen.getByText("Coming in F086")).toBeInTheDocument();
  });

  it("shows course-service as healthy when it is ready", async () => {
    signedIn();
    fakeApi({
      "GET /api/v1/admin/me": json(200, ADMIN),
      "GET /api/v1/health/ready": json(200, { status: "ok", database: "ok" }),
    });
    renderApp();
    expect(await screen.findByText("course-service healthy")).toBeInTheDocument();
  });

  it("shows course-service as not answering when the database is down", async () => {
    signedIn();
    fakeApi({
      "GET /api/v1/admin/me": json(200, ADMIN),
      "GET /api/v1/health/ready": json(503, { error: { code: "db_unavailable", message: "x", details: {} } }),
    });
    renderApp();
    expect(await screen.findByText("course-service not answering")).toBeInTheDocument();
  });

  it("an unknown address shows not found inside the console", async () => {
    signedIn();
    fakeApi({
      "GET /api/v1/admin/me": json(200, ADMIN),
      "GET /api/v1/health/ready": json(200, { status: "ok", database: "ok" }),
    });
    renderApp("/nowhere");
    expect(await screen.findByRole("heading", { name: "Page not found" })).toBeInTheDocument();
  });

  it("the API docs open without signing in", () => {
    const { calls } = fakeApi({});
    renderApp("/docs");
    expect(screen.getByRole("heading", { name: "API docs" })).toBeInTheDocument();
    expect(screen.queryByLabelText("Password")).not.toBeInTheDocument();
    expect(calls).toHaveLength(0);
  });
});
