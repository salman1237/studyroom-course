/** The one place the console calls course-service (same origin: nginx forwards /api/ to it). */
import type { components } from "./schema";

export type AdminSession = components["schemas"]["AdminSession"];
export type AdminMe = components["schemas"]["AdminMe"];
export type ReadyStatus = components["schemas"]["ReadyStatus"];
export type AdminOverview = components["schemas"]["AdminOverview"];
export type AttemptDay = components["schemas"]["AttemptDay"];
export type ImportRunSummary = components["schemas"]["ImportRunSummary"];
export type AdminCourse = components["schemas"]["AdminCourse"];
export type AdminCourseList = components["schemas"]["AdminCourseList"];
export type AdminCourseDetail = components["schemas"]["AdminCourseDetail"];
export type AdminPaper = components["schemas"]["AdminPaper"];
export type AdminRelease = components["schemas"]["AdminRelease"];
export type ImportRunItem = components["schemas"]["ImportRunItem"];
export type ImportRunPage = components["schemas"]["ImportRunPage"];
export type ImportRunDetail = components["schemas"]["ImportRunDetail"];
export type ImportSetResult = components["schemas"]["ImportSetResult"];
export type FieldIssue = components["schemas"]["FieldIssue"];
export type PaperImport = components["schemas"]["PaperImport"];
export type PaperImportPage = components["schemas"]["PaperImportPage"];
export type RankedList = components["schemas"]["RankedList"];
export type AdminReport = components["schemas"]["AdminReport"];
export type AdminReportList = components["schemas"]["AdminReportList"];
export type AdminReportDetail = components["schemas"]["AdminReportDetail"];
export type ReportedField = components["schemas"]["ReportedField"];
export type ReportStatus = "open" | "done" | "all";
export type StudentPage = components["schemas"]["StudentPage"];
export type StudentItem = components["schemas"]["StudentItem"];
export type StudentDetail = components["schemas"]["StudentDetail"];
export type StudentAttempt = components["schemas"]["StudentAttempt"];
export type StudentCourseProgress = components["schemas"]["StudentCourseProgress"];
export type Performance = components["schemas"]["Performance"];
export type QuestionInsights = components["schemas"]["QuestionInsights"];
export type QuestionInsight = components["schemas"]["QuestionInsight"];
export type AskedQuestion = components["schemas"]["AskedQuestion"];
export type StudentQuestions = components["schemas"]["StudentQuestions"];
export type InsightSource = AskedQuestion["source"];
export type DeletionRecord = components["schemas"]["DeletionRecord"];
export type DeletionPage = components["schemas"]["DeletionPage"];
export type AccountDeletionItem = components["schemas"]["AccountDeletionItem"];
export type AccountDeletionPage = components["schemas"]["AccountDeletionPage"];
export type AccountDeletionOutcome = components["schemas"]["CloseAccountDeletion"]["outcome"];
export type GuideRow = components["schemas"]["AdminUniversityRow"];
export type GuideDocument = components["schemas"]["AdminDocument"];
export type GuideSaved = components["schemas"]["AdminSaved"];
export type GuideChange = components["schemas"]["AdminChange"];

export const API_PREFIX = "/api/v1";

/** A course-service error envelope (or a network failure, as status 0 / code "network"). */
export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly details: Record<string, unknown>;

  constructor(status: number, code: string, message: string, details: Record<string, unknown> = {}) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

async function toApiError(response: Response): Promise<ApiError> {
  let body: unknown = null;
  try {
    body = await response.json();
  } catch {
    // Not JSON (a proxy page, say): fall through to a generic error.
  }
  const error = isRecord(body) ? body["error"] : null;
  if (isRecord(error) && typeof error["code"] === "string" && typeof error["message"] === "string") {
    const details = isRecord(error["details"]) ? error["details"] : {};
    return new ApiError(response.status, error["code"], error["message"], details);
  }
  return new ApiError(response.status, "http_error", `course-service answered ${response.status}.`);
}

export interface RequestOptions {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE";
  token?: string | null;
  body?: unknown;
  signal?: AbortSignal;
}

export async function request<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const headers: Record<string, string> = { Accept: "application/json" };
  if (options.body !== undefined) headers["Content-Type"] = "application/json";
  if (options.token) headers["Authorization"] = `Bearer ${options.token}`;
  let response: Response;
  try {
    response = await fetch(`${API_PREFIX}${path}`, {
      method: options.method ?? "GET",
      headers,
      body: options.body === undefined ? null : JSON.stringify(options.body),
      credentials: "omit",
      cache: "no-store",
      ...(options.signal ? { signal: options.signal } : {}),
    });
  } catch (cause) {
    if (cause instanceof DOMException && cause.name === "AbortError") throw cause;
    throw new ApiError(0, "network", "Can't reach course-service. Check your connection and try again.");
  }
  if (!response.ok) throw await toApiError(response);
  if (response.status === 204) return undefined as T;
  return (await response.json()) as T;
}

export const api = {
  signIn: (email: string, password: string) =>
    request<AdminSession>("/admin/session", { method: "POST", body: { email, password } }),
  me: (token: string, signal?: AbortSignal) =>
    request<AdminMe>("/admin/me", { token, ...(signal ? { signal } : {}) }),
  signOut: (token: string) => request<undefined>("/admin/session", { method: "DELETE", token }),
  ready: (signal?: AbortSignal) => request<ReadyStatus>("/health/ready", signal ? { signal } : {}),
  overview: (token: string, signal?: AbortSignal) =>
    request<AdminOverview>("/admin/overview", { token, ...(signal ? { signal } : {}) }),
  courses: (token: string, signal?: AbortSignal) =>
    request<AdminCourseList>("/admin/courses", { token, ...(signal ? { signal } : {}) }),
  course: (id: string) => (token: string, signal?: AbortSignal) =>
    request<AdminCourseDetail>(`/admin/courses/${encodeURIComponent(id)}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  importRuns: (page: number, perPage: number) => (token: string, signal?: AbortSignal) =>
    request<ImportRunPage>(`/admin/import-runs?page=${page}&per_page=${perPage}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  importNow: (token: string) => request<ImportRunItem>("/admin/import-runs", { method: "POST", token }),
  importRun: (id: string) => (token: string, signal?: AbortSignal) =>
    request<ImportRunDetail>(`/admin/import-runs/${encodeURIComponent(id)}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  paperImports: (noteCode: string, page: number, perPage: number) => (token: string, signal?: AbortSignal) =>
    request<PaperImportPage>(
      `/admin/papers/${encodeURIComponent(noteCode)}/imports?page=${page}&per_page=${perPage}`,
      { token, ...(signal ? { signal } : {}) },
    ),
  ranked: (token: string, signal?: AbortSignal) =>
    request<RankedList>("/admin/ranked", { token, ...(signal ? { signal } : {}) }),
  reports: (status: ReportStatus) => (token: string, signal?: AbortSignal) =>
    request<AdminReportList>(`/admin/reports?status=${status}`, { token, ...(signal ? { signal } : {}) }),
  report: (id: string) => (token: string, signal?: AbortSignal) =>
    request<AdminReportDetail>(`/admin/reports/${encodeURIComponent(id)}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  reportDone: (token: string, id: string) =>
    request<undefined>(`/admin/reports/${encodeURIComponent(id)}/done`, { method: "POST", token }),
  students: (q: string, page: number, perPage: number) => (token: string, signal?: AbortSignal) =>
    request<StudentPage>(
      `/admin/students?${new URLSearchParams({ ...(q ? { q } : {}), page: String(page), per_page: String(perPage) }).toString()}`,
      { token, ...(signal ? { signal } : {}) },
    ),
  student: (uid: string) => (token: string, signal?: AbortSignal) =>
    request<StudentDetail>(`/admin/students/${encodeURIComponent(uid)}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  questionInsights:
    (asked: {
      source: InsightSource;
      order: "hardest" | "easiest";
      subject: string;
      university: string;
      atLeast: number;
      page: number;
      perPage: number;
    }) =>
    (token: string, signal?: AbortSignal) =>
      request<QuestionInsights>(
        `/admin/insights/questions?${new URLSearchParams({
          source: asked.source,
          order: asked.order,
          ...(asked.subject ? { subject: asked.subject } : {}),
          ...(asked.university ? { university: asked.university } : {}),
          at_least: String(asked.atLeast),
          page: String(asked.page),
          per_page: String(asked.perPage),
        }).toString()}`,
        { token, ...(signal ? { signal } : {}) },
      ),
  studentQuestions:
    (uid: string, source: InsightSource, page: number, perPage: number) =>
    (token: string, signal?: AbortSignal) =>
      request<StudentQuestions>(
        `/admin/insights/students/${encodeURIComponent(uid)}/questions?source=${source}&page=${page}&per_page=${perPage}`,
        { token, ...(signal ? { signal } : {}) },
      ),
  deleteStudentData: (token: string, uid: string, confirm: string) =>
    request<DeletionRecord>(`/admin/students/${encodeURIComponent(uid)}/deletion`, {
      method: "POST",
      token,
      body: { confirm },
    }),
  accountDeletions:
    (status: "open" | "closed", page: number, perPage: number) => (token: string, signal?: AbortSignal) =>
      request<AccountDeletionPage>(
        `/admin/account-deletions?status=${status}&page=${page}&per_page=${perPage}`,
        { token, ...(signal ? { signal } : {}) },
      ),
  closeAccountDeletion: (token: string, id: string, outcome: AccountDeletionOutcome, confirm: string) =>
    request<AccountDeletionItem>(`/admin/account-deletions/${encodeURIComponent(id)}/close`, {
      method: "POST",
      token,
      body: { outcome, confirm },
    }),
  /** The public page (no console session): a Campus365 sign-in proves whose account it is. */
  deleteAccount: (email: string, password: string) =>
    request<unknown>("/account-deletion", { method: "POST", body: { email, password } }),
  guideUniversities: (token: string, signal?: AbortSignal) =>
    request<GuideRow[]>("/admin/guide/universities", { token, ...(signal ? { signal } : {}) }),
  guideUniversity: (id: string) => (token: string, signal?: AbortSignal) =>
    request<GuideDocument>(`/admin/guide/universities/${encodeURIComponent(id)}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
  saveGuideUniversity: (token: string, id: string, doc: Record<string, unknown>, version: string | null) =>
    request<GuideSaved>(`/admin/guide/universities/${encodeURIComponent(id)}`, {
      method: "PUT",
      token,
      body: { doc, version },
    }),
  guideChanges: (universityId: string | null, limit: number) => (token: string, signal?: AbortSignal) =>
    request<GuideChange[]>(
      `/admin/guide/changes?${new URLSearchParams({ ...(universityId ? { university_id: universityId } : {}), limit: String(limit) }).toString()}`,
      { token, ...(signal ? { signal } : {}) },
    ),
  deletions: (page: number, perPage: number) => (token: string, signal?: AbortSignal) =>
    request<DeletionPage>(`/admin/deletions?page=${page}&per_page=${perPage}`, {
      token,
      ...(signal ? { signal } : {}),
    }),
};
