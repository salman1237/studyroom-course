import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import { ADMIN, envelope, fakeApi, json, READY, STUDENT_UID } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";

async function fillAndSubmit(email = "test@example.com", password = "test-password") {
  const user = userEvent.setup();
  await user.type(screen.getByLabelText("Email"), email);
  await user.type(screen.getByLabelText("Password"), password);
  await user.click(screen.getByRole("button", { name: "Sign in" }));
  return user;
}

describe("sign-in", () => {
  it("opens on the sign-in form when no session is saved", () => {
    const { calls } = fakeApi({ ...READY });
    renderApp();
    expect(screen.getByRole("heading", { name: "Sign in with Campus365" })).toBeInTheDocument();
    expect(calls).toHaveLength(0);
  });

  it("an admin signs in and lands on the console with the sidebar", async () => {
    const { calls } = fakeApi({
      ...READY,
      "POST /api/v1/admin/session": json(200, { token: "test-token", ...ADMIN }),
    });
    renderApp();
    await fillAndSubmit();

    expect(await screen.findByRole("navigation", { name: "Admin sections" })).toBeInTheDocument();
    for (const label of [
      "Overview",
      "Courses & papers",
      "Question reports",
      "Students",
      "University guide",
      "API docs",
    ]) {
      expect(screen.getByRole("link", { name: label })).toBeInTheDocument();
    }
    expect(screen.getByText("test admin")).toBeInTheDocument();
    expect(screen.getByRole("heading", { name: "Overview" })).toBeInTheDocument();
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBe("test-token");
    expect(window.localStorage.length).toBe(0);

    const signIn = calls.find((c) => c.path === "/api/v1/admin/session");
    expect(signIn?.method).toBe("POST");
    expect(signIn?.body).toEqual({ email: "test@example.com", password: "test-password" });
    expect(signIn?.headers["authorization"]).toBeUndefined();
  });

  it("a non-admin is told so and shown their own user id, and nothing is kept", async () => {
    fakeApi({
      ...READY,
      "POST /api/v1/admin/session": envelope(403, "not_admin", "This Campus365 account isn't an admin.", {
        uid: STUDENT_UID,
      }),
    });
    renderApp();
    await fillAndSubmit();

    expect(await screen.findByText("You're signed in, but not an admin yet")).toBeInTheDocument();
    expect(screen.getByText(STUDENT_UID)).toBeInTheDocument();
    expect(screen.queryByRole("navigation", { name: "Admin sections" })).not.toBeInTheDocument();
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();

    await userEvent.setup().click(screen.getByRole("button", { name: "Use another account" }));
    expect(screen.getByLabelText("Password")).toHaveValue("");
  });

  it("wrong credentials show course-service's message and keep the email", async () => {
    fakeApi({
      ...READY,
      "POST /api/v1/admin/session": envelope(401, "credentials_invalid", "Wrong email or password."),
    });
    renderApp();
    await fillAndSubmit();

    expect(await screen.findByRole("alert")).toHaveTextContent("Wrong email or password.");
    expect(screen.getByLabelText("Email")).toHaveValue("test@example.com");
    expect(screen.getByLabelText("Password")).toHaveValue("");
  });

  it("a network failure says course-service can't be reached", async () => {
    fakeApi({ ...READY, "POST /api/v1/admin/session": "network" });
    renderApp();
    await fillAndSubmit();
    expect(await screen.findByRole("alert")).toHaveTextContent("Can't reach course-service");
  });
});

describe("saved session", () => {
  it("is checked with /admin/me and opens the console", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    const { calls } = fakeApi({ ...READY, "GET /api/v1/admin/me": json(200, ADMIN) });
    renderApp("/students");

    expect(screen.getByRole("status")).toHaveTextContent("Checking your session");
    expect(await screen.findByRole("heading", { name: "Students" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Students" })).toHaveAttribute("aria-current", "page");
    const me = calls.find((c) => c.path === "/api/v1/admin/me");
    expect(me?.headers["authorization"]).toBe("Bearer test-token");
  });

  it("an expired token returns to sign-in and is forgotten", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    fakeApi({ ...READY, "GET /api/v1/admin/me": envelope(401, "auth_invalid", "Sign in again.") });
    renderApp();

    expect(await screen.findByRole("alert")).toHaveTextContent("Your session ended. Sign in again.");
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
  });

  it("an account taken off the admin list returns to sign-in", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    fakeApi({
      ...READY,
      "GET /api/v1/admin/me": envelope(403, "not_admin", "Not an admin.", { uid: STUDENT_UID }),
    });
    renderApp();
    expect(await screen.findByRole("alert")).toHaveTextContent("Your session ended.");
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
  });

  it("sign out ends the Campus365 session and forgets the token", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    const { calls } = fakeApi({
      ...READY,
      "GET /api/v1/admin/me": json(200, ADMIN),
      "DELETE /api/v1/admin/session": json(204),
    });
    renderApp();
    await userEvent.setup().click(await screen.findByRole("button", { name: "Sign out" }));

    expect(await screen.findByRole("heading", { name: "Sign in with Campus365" })).toBeInTheDocument();
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
    await waitFor(() =>
      expect(calls.find((c) => c.method === "DELETE")?.headers["authorization"]).toBe("Bearer test-token"),
    );
  });
});

describe("course-service down at startup", () => {
  it("keeps the session and offers a retry that opens the console once it answers", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    let up = false;
    fakeApi({
      ...READY,
      "GET /api/v1/admin/me": () =>
        up ? json(200, ADMIN) : envelope(503, "identity_unavailable", "Campus365 isn't answering."),
    });
    renderApp();

    expect(await screen.findByRole("alert")).toHaveTextContent("Campus365 isn't answering.");
    expect(screen.queryByLabelText("Password")).not.toBeInTheDocument();
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBe("test-token");

    up = true;
    await userEvent.setup().click(screen.getByRole("button", { name: "Try again" }));
    expect(await screen.findByRole("navigation", { name: "Admin sections" })).toBeInTheDocument();
  });

  it("sign out from there ends the saved Campus365 session", async () => {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    const { calls } = fakeApi({
      ...READY,
      "GET /api/v1/admin/me": "network",
      "DELETE /api/v1/admin/session": json(204),
    });
    renderApp();
    await userEvent.setup().click(await screen.findByRole("button", { name: "Sign out" }));

    expect(await screen.findByRole("heading", { name: "Sign in with Campus365" })).toBeInTheDocument();
    expect(window.sessionStorage.getItem(TOKEN_KEY)).toBeNull();
    await waitFor(() =>
      expect(calls.find((c) => c.method === "DELETE")?.headers["authorization"]).toBe("Bearer test-token"),
    );
  });
});
