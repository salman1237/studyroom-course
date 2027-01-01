import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

import type { AccountDeletionItem } from "../api/client";
import { ADMIN, envelope, fakeApi, json, READY, STUDENT_UID, type Call, type Reply } from "../test/fakeApi";
import { renderApp } from "../test/render";

const TOKEN_KEY = "admission-aid.admin.token";
const ID = "aaaaaaaa-0000-4000-8000-000000000018";
const ASK = "POST /api/v1/account-deletion";
const CLOSE = `POST /api/v1/admin/account-deletions/${ID}/close`;
const EMAIL = "test@example.com";
const PASSWORD = "test-password";
const DAY = 86_400_000;

function asked(changes: Partial<AccountDeletionItem> = {}): AccountDeletionItem {
  return {
    id: ID,
    uid: STUDENT_UID,
    username: "rahim_01",
    uid_hash: "0123456789abcdef",
    source: "app",
    status: "open",
    requested_at: new Date(Date.now() - 2 * DAY).toISOString(),
    closed_at: null,
    closed_by_uid: null,
    closed_by_username: null,
    ...changes,
  };
}

const page = (items: AccountDeletionItem[], total = items.length) =>
  json(200, { items, page: 1, per_page: 20, total });

describe("the public page", () => {
  async function fill(user: ReturnType<typeof userEvent.setup>) {
    await user.type(screen.getByLabelText(/^Email/), ` ${EMAIL} `);
    await user.type(screen.getByLabelText(/^Password/), PASSWORD);
    await user.click(screen.getByRole("checkbox"));
  }

  it("opens without a console sign-in and says what is deleted, in English and Bangla", () => {
    const { calls } = fakeApi(READY);
    renderApp("/delete-account");
    expect(screen.getByRole("heading", { name: /^Delete your account/ })).toBeInTheDocument();
    expect(screen.queryByText("Sign in with Campus365")).not.toBeInTheDocument();
    expect(screen.getByText("After that:")).toBeInTheDocument();
    expect(screen.getByText("তারপর:")).toBeInTheDocument();
    expect(calls).toEqual([]);
  });

  it("sends the sign-in once, only after the box is ticked, and then says it is done", async () => {
    const user = userEvent.setup();
    const { calls } = fakeApi({ [ASK]: json(202, { requested_at: "2027-01-01T10:00:00Z" }) });
    renderApp("/delete-account/");
    await user.type(screen.getByLabelText(/^Email/), ` ${EMAIL} `);
    await user.type(screen.getByLabelText(/^Password/), PASSWORD);
    expect(screen.getByRole("button", { name: /^Delete my account/ })).toBeDisabled();
    await user.click(screen.getByRole("checkbox"));
    await user.click(screen.getByRole("button", { name: /^Delete my account/ }));
    expect(await screen.findByRole("status")).toHaveTextContent(/Your request is in/);
    expect(screen.getByRole("status")).toHaveFocus();
    expect(screen.queryByLabelText(/^Password/)).not.toBeInTheDocument();
    expect(calls.map((c) => [c.method, c.path, c.body])).toEqual([
      ["POST", "/api/v1/account-deletion", { email: EMAIL, password: PASSWORD }],
    ]);
    expect(calls[0]?.headers).not.toHaveProperty("authorization");
    expect(window.sessionStorage.length + window.localStorage.length).toBe(0);
  });

  it.each<[string, Reply, RegExp]>([
    [
      "a wrong password",
      envelope(401, "credentials_invalid", "no"),
      /password isn't right. Nothing was deleted/,
    ],
    ["too many tries", envelope(429, "too_many_tries", "no"), /Nothing was deleted. Try again in a minute/],
    [
      "Campus365 down",
      envelope(503, "identity_unavailable", "no"),
      /Campus365 can't check.*Nothing was deleted/,
    ],
    [
      "our database down",
      envelope(503, "db_unavailable", "no"),
      /can't be done right now. Nothing was deleted/,
    ],
    ["no answer", "network", /may have arrived all the same.*হয়তো তবু পৌঁছে গেছে/],
    ["a proxy's error", json(502, "<html>"), /may have arrived all the same/],
  ])("explains %s, clears the password and keeps the email", async (_name, reply, words) => {
    const user = userEvent.setup();
    fakeApi({ [ASK]: reply });
    renderApp("/delete-account");
    await fill(user);
    await user.click(screen.getByRole("button", { name: /^Delete my account/ }));
    expect(await screen.findByRole("alert")).toHaveTextContent(words);
    expect(screen.getByLabelText(/^Password/)).toHaveValue("");
    expect(screen.getByLabelText(/^Email/)).toHaveValue(EMAIL);
    expect(screen.queryByText(/Your request is in/)).not.toBeInTheDocument();
  });
});

describe("the console's queue", () => {
  function console_(requests: Reply | ((call: Call) => Reply), close: Reply = json(404)) {
    window.sessionStorage.setItem(TOKEN_KEY, "test-token");
    return fakeApi({
      ...READY,
      "GET /api/v1/admin/me": json(200, ADMIN),
      "GET /api/v1/admin/students": json(200, { items: [], page: 1, per_page: 20, total: 0 }),
      "GET /api/v1/admin/deletions": json(200, { items: [], page: 1, per_page: 20, total: 0 }),
      "GET /api/v1/admin/account-deletions": requests,
      [CLOSE]: close,
    });
  }

  const section = async () =>
    within(await screen.findByRole("region", { name: "Account deletion requests" }));

  it("shows who asked, where, and for how long they have waited", async () => {
    console_(
      page(
        [
          asked({ id: "1", username: "old", requested_at: new Date(Date.now() - 21.5 * DAY).toISOString() }),
          asked({ id: "2", username: "new", requested_at: new Date(Date.now() - 0.5 * DAY).toISOString() }),
          asked({ source: "web" }),
        ],
        25,
      ),
    );
    renderApp("/students");
    const queue = await section();
    expect(await queue.findByText("21 days waiting")).toBeInTheDocument();
    expect(queue.getByText("today")).toBeInTheDocument();
    expect(queue.getByText("2 days waiting")).toBeInTheDocument();
    expect(queue.getByText(/on the web page/)).toBeInTheDocument();
    expect(queue.getByText("The oldest 3 of 25.")).toBeInTheDocument();
  });

  it.each([
    ["Campus365 has deleted it…", "deleted", "Closed: rahim_01's account is deleted."],
    ["Student took it back…", "withdrawn", "Closed: rahim_01 took the request back; the account stays."],
  ])("%s closes it once the username is typed exactly", async (button, outcome, said) => {
    const user = userEvent.setup();
    let closed = false;
    const { calls } = console_(() => page(closed ? [] : [asked()]), json(200, asked({ status: "deleted" })));
    renderApp("/students");
    const queue = await section();
    await user.click(await queue.findByRole("button", { name: button }));
    const confirm = queue.getByRole("button", { name: "Close the request" });
    await user.type(queue.getByRole("textbox"), "Rahim_01");
    expect(confirm).toBeDisabled();
    await user.clear(queue.getByRole("textbox"));
    await user.type(queue.getByRole("textbox"), "rahim_01");
    closed = true;
    await user.click(confirm);
    expect(await screen.findByText(said)).toBeInTheDocument();
    expect(await queue.findByText("None waiting.")).toBeInTheDocument();
    const sent = calls.filter((c) => c.method === "POST");
    expect(sent.map((c) => c.body)).toEqual([{ outcome, confirm: "rahim_01" }]);
    expect(sent[0]?.headers["authorization"]).toBe("Bearer test-token");
  });

  it("asks for the uid when there is no username, and shows why a close was refused", async () => {
    const user = userEvent.setup();
    console_(
      page([asked({ username: null })]),
      envelope(409, "account_deletion_closed", "This request is closed already."),
    );
    renderApp("/students");
    const queue = await section();
    await user.click(await queue.findByRole("button", { name: "Campus365 has deleted it…" }));
    await user.type(queue.getByRole("textbox"), STUDENT_UID);
    await user.click(queue.getByRole("button", { name: "Close the request" }));
    expect(await queue.findByRole("alert")).toHaveTextContent("This request is closed already.");
    await user.click(queue.getByRole("button", { name: "Cancel" }));
    expect(queue.queryByRole("textbox")).not.toBeInTheDocument();
  });

  it("an ended session goes back to sign-in", async () => {
    const user = userEvent.setup();
    console_(page([asked()]), envelope(401, "token_invalid", "ended"));
    renderApp("/students");
    const queue = await section();
    await user.click(await queue.findByRole("button", { name: "Student took it back…" }));
    await user.type(queue.getByRole("textbox"), "rahim_01");
    await user.click(queue.getByRole("button", { name: "Close the request" }));
    await waitFor(() => expect(screen.getByText("Sign in with Campus365")).toBeInTheDocument());
  });
});
