import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";

import contractText from "../../../../packages/api-contract/openapi.json?raw";
import { AuthProvider } from "../auth/AuthContext";
import { ADMIN, READY, envelope, fakeApi, json } from "../test/fakeApi";
import { renderApp } from "../test/render";
import { ApiDocs } from "./ApiDocs";
import { parseContract } from "./docs/contract";
import { Prose, SchemaFields } from "./docs/parts";
import { SHOWN_LIMIT } from "./docs/TryIt";

const TOKEN_KEY = "admission-aid.admin.token";
const SIGNED_IN = { "GET /api/v1/admin/me": json(200, ADMIN), ...READY };

function signedIn() {
  window.sessionStorage.setItem(TOKEN_KEY, "test-token");
}

/** The try-it panel (the console's health card is a status too). */
function tryPanel() {
  return within(screen.getByRole("region", { name: "Try it" }));
}

/** Open a docs address and wait for the page (it loads lazily). */
async function openDocs(path: string) {
  renderApp(path);
  await screen.findByRole("navigation", { name: "Endpoints" });
}

/** Wait for the try-it's answer, and check its status line. */
async function answered(status: string) {
  await tryPanel().findByRole("region", { name: "Response body" });
  expect(tryPanel().getByRole("status")).toHaveTextContent(status);
}

function docsAt(op: string, extra = "") {
  return `/docs?op=${encodeURIComponent(op)}${extra}`;
}

/** Every "METHOD /path" of the committed contract, read straight from the file (not through the page's reader). */
function contractOperations(): string[] {
  const doc = JSON.parse(contractText) as { paths: Record<string, Record<string, unknown>> };
  const methods = ["get", "post", "put", "patch", "delete", "head", "options", "trace"];
  return Object.entries(doc.paths).flatMap(([path, item]) =>
    Object.keys(item)
      .filter((key) => methods.includes(key))
      .map((method) => `${method.toUpperCase()} ${path}`),
  );
}

describe("API docs", () => {
  it("lists every operation of the committed contract, and nothing else", async () => {
    await openDocs("/docs");
    const nav = screen.getByRole("navigation", { name: "Endpoints" });
    const listed = within(nav)
      .getAllByRole("link")
      .map((link) => link.textContent?.replace(/\s+/g, " ").trim());
    const expected = contractOperations();
    expect(expected.length).toBeGreaterThanOrEqual(41);
    for (const operation of expected) expect(listed).toContain(operation);
    expect(listed).toHaveLength(expected.length);
  });

  it("opens without signing in, with a way to the console's sign-in", async () => {
    const { calls } = fakeApi({});
    await openDocs("/docs");
    expect(screen.getByRole("heading", { level: 1, name: "API docs" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Console sign-in" })).toHaveAttribute("href", "/");
    expect(screen.getByRole("link", { name: "Download openapi.json" })).toHaveAttribute(
      "download",
      "openapi.json",
    );
    expect(screen.getByText("https://api-studyroom.salmandev.io")).toBeInTheDocument();
    expect(calls).toEqual([]);
  });

  it("shows an operation's auth, parameters, body fields and every status, from the contract", async () => {
    await openDocs(docsAt("POST /api/v1/admin/students/{uid}/deletion"));
    const op = screen.getByRole("article");
    expect(
      within(op).getByRole("heading", { level: 2, name: "/api/v1/admin/students/{uid}/deletion" }),
    ).toBeInTheDocument();
    expect(
      within(op).getByText("Console admin: a Campus365 token of an account in ADMIN_UIDS"),
    ).toBeInTheDocument();
    // the description's `code` is shown as code, as text
    expect(within(op).getByText("confirmation_mismatch").tagName).toBe("CODE");

    const params = within(op).getByRole("table", { name: "Parameters" });
    const uid = within(params).getByRole("rowheader", { name: /uid/ });
    expect(uid).toHaveTextContent("required");
    expect(within(params).getByText("path")).toBeInTheDocument();

    expect(within(op).getByText(/application\/json/).parentElement).toHaveTextContent(
      "application/json, required: DeleteStudentData",
    );
    expect(within(op).getByRole("rowheader", { name: /confirm/ })).toHaveTextContent("required");

    const responses = within(op).getByRole("table", { name: "Responses" });
    const statuses = [...responses.querySelectorAll(":scope > tbody > tr > th")].map(
      (cell) => cell.textContent,
    );
    expect(statuses).toEqual(["201", "401", "403", "404", "422", "503"]);
    expect(within(responses).getAllByText(/Error envelope/)).toHaveLength(5);
    await userEvent.setup().click(within(responses).getByText("Fields of the 201 body"));
    expect(within(responses).getByRole("rowheader", { name: /by_username/ })).toBeInTheDocument();
  });

  it("the address keeps the chosen operation; choosing another updates it", async () => {
    await openDocs(docsAt("GET /api/v1/courses"));
    expect(screen.getByRole("heading", { level: 2, name: "/api/v1/courses" })).toBeInTheDocument();
    const link = screen.getByRole("link", { name: "GET /api/v1/courses" });
    expect(link).toHaveAttribute("aria-current", "true");
    await userEvent.setup().click(screen.getByRole("link", { name: "GET /api/v1/health/ready" }));
    expect(screen.getByRole("heading", { level: 2, name: "/api/v1/health/ready" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "GET /api/v1/health/ready" })).toHaveAttribute(
      "aria-current",
      "true",
    );
  });

  it("an unknown operation in the address opens the first one", async () => {
    await openDocs(docsAt("GET /api/v1/nowhere"));
    expect(screen.getByRole("heading", { level: 2, name: "/api/v1/health" })).toBeInTheDocument();
  });

  it("search narrows the list, and says when nothing matches", async () => {
    await openDocs("/docs");
    const user = userEvent.setup();
    const search = screen.getByRole("searchbox", { name: "Search endpoints" });
    await user.type(search, "admin guide universities");
    const nav = screen.getByRole("navigation", { name: "Endpoints" });
    expect(
      within(nav)
        .getAllByRole("link")
        .map((link) => link.textContent?.replace(/\s+/g, " ").trim()),
    ).toEqual([
      "GET /api/v1/admin/guide/universities",
      "GET /api/v1/admin/guide/universities/{university_id}",
      "PUT /api/v1/admin/guide/universities/{university_id}",
    ]);
    await user.clear(search);
    await user.type(search, "zebra");
    expect(within(nav).getByText("No endpoint matches “zebra”.")).toBeInTheDocument();
  });

  it("a public read is sent without a token, and the answer is shown", async () => {
    const { calls } = fakeApi(READY);
    await openDocs(docsAt("GET /api/v1/health/ready"));
    await userEvent.setup().click(screen.getByRole("button", { name: "Send GET" }));
    await answered("200");
    expect(screen.getByLabelText("Response body")).toHaveTextContent('"database": "ok"');
    expect(calls).toHaveLength(1);
    expect(calls[0]?.path).toBe("/api/v1/health/ready");
    expect(calls[0]?.headers["authorization"]).toBeUndefined();
  });

  it("an admin read is sent with the session; the token never appears on the page", async () => {
    signedIn();
    const { calls } = fakeApi({
      ...SIGNED_IN,
      "GET /api/v1/admin/students": json(200, { items: [], total: 0, page: 1, per_page: 20 }),
    });
    await openDocs(docsAt("GET /api/v1/admin/students"));
    const user = userEvent.setup();
    const send = await screen.findByRole("button", { name: "Send GET" });
    await user.type(screen.getByLabelText("q"), "rahim");
    await user.click(send);
    await answered("200");
    const call = calls.find((c) => c.path === "/api/v1/admin/students");
    expect(call?.headers["authorization"]).toBe("Bearer test-token");
    expect(call?.search).toBe("?q=rahim");
    expect(document.body.textContent).not.toContain("test-token");
    expect(screen.getByLabelText("curl")).toHaveTextContent('-H "Authorization: Bearer $TOKEN"');
  });

  it("an admin read, signed out, asks to sign in and sends nothing", async () => {
    const { calls } = fakeApi({});
    await openDocs(docsAt("GET /api/v1/admin/overview"));
    expect(screen.queryByRole("button", { name: "Send GET" })).not.toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Sign in to the console" })).toHaveAttribute("href", "/");
    expect(calls).toEqual([]);
  });

  it("writes and students' routes can't be sent from the page; the curl shows how", async () => {
    await openDocs(docsAt("DELETE /api/v1/me"));
    expect(screen.queryByRole("button", { name: /Send/ })).not.toBeInTheDocument();
    expect(
      screen.getByText(/only sends reads \(GET\), so it can never change or delete data/),
    ).toBeInTheDocument();
    expect(screen.getByLabelText("curl")).toHaveTextContent(
      `curl -X DELETE 'https://api-studyroom.salmandev.io/api/v1/me' \\ -H "Authorization: Bearer $TOKEN"`,
    );
  });

  it("a student's read isn't sent with the admin session", async () => {
    signedIn();
    const { calls } = fakeApi(SIGNED_IN);
    await openDocs(docsAt("GET /api/v1/me/progress"));
    await screen.findByRole("link", { name: "API docs" }); // signed in: the console's sidebar
    expect(screen.getByText(/needs a student's own token/)).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: /Send/ })).not.toBeInTheDocument();
    expect(calls.map((c) => c.path)).not.toContain("/api/v1/me/progress");
  });

  it("a path parameter must be filled first, and is sent encoded", async () => {
    signedIn();
    const { calls } = fakeApi({
      ...SIGNED_IN,
      "GET /api/v1/admin/students/a%20b%2Fc": envelope(404, "student_not_found", "No such student."),
    });
    await openDocs(docsAt("GET /api/v1/admin/students/{uid}"));
    const user = userEvent.setup();
    const send = await screen.findByRole("button", { name: "Send GET" });
    expect(send).toBeDisabled();
    expect(screen.getByText("Fill in uid first.")).toBeInTheDocument();
    await user.type(screen.getByLabelText("uid (path, required)"), "a b/c");
    expect(screen.getByLabelText("curl")).toHaveTextContent("/api/v1/admin/students/a%20b%2Fc");
    await user.click(send);
    // an error answer is shown as it came
    await answered("404");
    expect(screen.getByLabelText("Response body")).toHaveTextContent('"code": "student_not_found"');
    expect(calls.some((c) => c.path === "/api/v1/admin/students/a%20b%2Fc")).toBe(true);
  });

  it("a choice parameter offers the contract's values, and not sending it is the default", async () => {
    const { calls } = fakeApi({ "GET /api/v1/universities": json(200, { items: [] }) });
    await openDocs(docsAt("GET /api/v1/universities"));
    const user = userEvent.setup();
    const ownership = screen.getByLabelText("ownership");
    expect(
      within(ownership)
        .getAllByRole("option")
        .map((o) => o.textContent),
    ).toEqual(["(not sent)", "public", "private"]);
    await user.selectOptions(ownership, "private");
    await user.click(screen.getByRole("button", { name: "Send GET" }));
    await answered("200");
    expect(calls[0]?.search).toBe("?ownership=private");
  });

  it("a long answer is cut, saying how much is left out", async () => {
    const big = {
      universities: Array.from({ length: 2000 }, (_, i) => ({ id: `U${i}`, name: "x".repeat(20) })),
    };
    fakeApi({ "GET /api/v1/guide": json(200, big) });
    await openDocs(docsAt("GET /api/v1/guide"));
    await userEvent.setup().click(screen.getByRole("button", { name: "Send GET" }));
    await answered("200");
    const body = screen.getByLabelText("Response body").textContent ?? "";
    expect(body).toMatch(/… [\d,]+ more characters not shown$/);
    expect(body.length).toBeLessThan(SHOWN_LIMIT + 100);
  });

  it("says so when course-service can't be reached", async () => {
    fakeApi({ "GET /api/v1/health": "network" });
    await openDocs(docsAt("GET /api/v1/health"));
    await userEvent.setup().click(screen.getByRole("button", { name: "Send GET" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Can't reach course-service.");
  });

  it("a path value of . or .. is refused, and a quote can't break the copied curl line", async () => {
    signedIn();
    const { calls } = fakeApi(SIGNED_IN);
    await openDocs(docsAt("GET /api/v1/admin/students/{uid}"));
    const user = userEvent.setup();
    const send = await screen.findByRole("button", { name: "Send GET" });
    await user.type(screen.getByLabelText("uid (path, required)"), "..");
    expect(send).toBeDisabled();
    expect(screen.getByText(/uid can't be "\." or "\.\.": it would change the route\./)).toBeInTheDocument();
    await user.clear(screen.getByLabelText("uid (path, required)"));
    await user.type(screen.getByLabelText("uid (path, required)"), "o'neil");
    expect(screen.getByLabelText("curl")).toHaveTextContent("/api/v1/admin/students/o%27neil'");
    expect(calls.map((c) => c.path)).not.toContain("/api/v1/admin/");
  });

  it("a 401 on an admin read says the session has ended", async () => {
    signedIn();
    fakeApi({
      ...SIGNED_IN,
      "GET /api/v1/admin/overview": envelope(401, "token_invalid", "The token was rejected."),
    });
    await openDocs(docsAt("GET /api/v1/admin/overview"));
    await userEvent.setup().click(await screen.findByRole("button", { name: "Send GET" }));
    await answered("401");
    expect(tryPanel().getByRole("status")).toHaveTextContent(
      "Your session has ended: sign in to the console again.",
    );
  });

  it("the sign-in and sign-out routes say what they take", async () => {
    await openDocs(docsAt("POST /api/v1/admin/session"));
    expect(
      screen.getByText("None: this is a sign-in (a Campus365 email and password in the body)"),
    ).toBeInTheDocument();
    expect(screen.getByLabelText("curl")).not.toHaveTextContent("Authorization");
    await userEvent.setup().click(screen.getByRole("link", { name: "DELETE /api/v1/admin/guide/session" }));
    expect(screen.getByText("Any Campus365 token: it signs that token out")).toBeInTheDocument();
    expect(screen.getByLabelText("curl")).toHaveTextContent('-H "Authorization: Bearer $TOKEN"');
  });

  it("choosing an operation moves focus to it", async () => {
    await openDocs(docsAt("GET /api/v1/courses"));
    await userEvent.setup().click(screen.getByRole("link", { name: "GET /api/v1/health/ready" }));
    expect(screen.getByRole("heading", { level: 2, name: "/api/v1/health/ready" })).toHaveFocus();
  });

  it("a longer docs address opens the docs, signed in or not", async () => {
    signedIn();
    fakeApi(SIGNED_IN);
    renderApp("/docs/anything");
    await screen.findByRole("link", { name: "API docs" });
    expect(await screen.findByRole("navigation", { name: "Endpoints" })).toBeInTheDocument();
    expect(screen.queryByRole("heading", { name: "Page not found" })).not.toBeInTheDocument();
  });

  it("is a section of the console when signed in", async () => {
    signedIn();
    fakeApi(SIGNED_IN);
    await openDocs("/docs");
    const sidebarLink = await screen.findByRole("link", { name: "API docs" });
    expect(sidebarLink).toHaveAttribute("aria-current", "page");
    expect(screen.queryByRole("link", { name: "Console sign-in" })).not.toBeInTheDocument();
  });
});

describe("API docs parts", () => {
  it("a description is text: HTML in it is shown, never run", () => {
    render(<Prose text={"Use `<b>bold</b>` or <img src=x onerror=alert(1)>.\n\nSecond paragraph."} />);
    expect(screen.getByText("<b>bold</b>").tagName).toBe("CODE");
    expect(document.querySelector("img")).toBeNull();
    expect(document.querySelectorAll("p")).toHaveLength(2);
  });

  it("a schema that refers to itself is listed once, without looping", async () => {
    const schemas = {
      Node: {
        title: "Node",
        type: "object",
        properties: { name: { type: "string" }, child: { $ref: "#/components/schemas/Node" } },
      },
    };
    render(<SchemaFields schema={{ $ref: "#/components/schemas/Node" }} schemas={schemas} />);
    await userEvent.setup().click(screen.getByText("Fields of Node"));
    // the nested table lists Node's fields once, and doesn't open Node again inside itself
    expect(screen.getAllByRole("rowheader", { name: "child" })).toHaveLength(2);
    expect(screen.getAllByText("Fields of Node")).toHaveLength(1);
  });

  it("reads a contract given to it (the page isn't tied to one file)", () => {
    const contract = parseContract(
      JSON.stringify({
        info: { title: "t", version: "9" },
        paths: {
          "/api/v1/x": {
            get: { tags: ["x"], summary: "X marks", responses: { "200": { description: "OK" } } },
          },
        },
      }),
    );
    render(
      <MemoryRouter>
        <AuthProvider>
          <ApiDocs contract={contract} />
        </AuthProvider>
      </MemoryRouter>,
    );
    expect(screen.getByRole("link", { name: "GET /api/v1/x" })).toBeInTheDocument();
    expect(screen.getByText("X marks")).toBeInTheDocument();
    expect(screen.getByText(/1 operation\./)).toBeInTheDocument();
  });
});
