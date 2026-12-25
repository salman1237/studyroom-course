import { api, ApiError, request } from "./client";
import { envelope, fakeApi, json } from "../test/fakeApi";

describe("api client", () => {
  it("turns an error envelope into an ApiError with its code and details", async () => {
    fakeApi({ "GET /api/v1/x": envelope(409, "conflict", "Already done.", { id: "a" }) });
    const error = await request("/x").catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({
      status: 409,
      code: "conflict",
      message: "Already done.",
      details: { id: "a" },
    });
  });

  it("names the status when the error isn't an envelope", async () => {
    fakeApi({ "GET /api/v1/x": json(502, "<html>bad gateway</html>") });
    await expect(request("/x")).rejects.toMatchObject({ status: 502, code: "http_error" });
  });

  it("sends no cookies and asks for no caching", async () => {
    const { fetchMock } = fakeApi({
      "GET /api/v1/health/ready": json(200, { status: "ok", database: "ok" }),
    });
    await api.ready();
    const init = fetchMock.mock.calls[0]?.[1];
    expect(init).toMatchObject({ credentials: "omit", cache: "no-store" });
  });

  it("answers undefined for 204", async () => {
    fakeApi({ "DELETE /api/v1/admin/session": json(204) });
    await expect(api.signOut("test-token")).resolves.toBeUndefined();
  });
});
