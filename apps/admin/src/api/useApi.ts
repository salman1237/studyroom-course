import { useCallback, useEffect, useRef, useState } from "react";

import { useAuth } from "../auth/AuthContext";
import { ApiError } from "./client";

export type Loaded<T> =
  | { status: "loading"; data: T | null }
  | { status: "error"; data: T | null; message: string }
  | { status: "ok"; data: T };

/** Loads an admin route with the signed-in admin's token. A 401 or 403 ends the session and the sign-in page says
 * which (session ended, or no longer an admin); any other failure keeps the last data and offers a retry. A reload
 * keeps the last data on screen. A change of `refreshKey` (a parent's Refresh) fetches again too, keeping the data
 * on screen meanwhile. */
export function useAdminApi<T>(load: (token: string, signal: AbortSignal) => Promise<T>, refreshKey = 0) {
  const { state, expire } = useAuth();
  const token = state.status === "signedIn" ? state.token : null;
  const [result, setResult] = useState<Loaded<T>>({ status: "loading", data: null });
  const [round, setRound] = useState(0);
  const loadRef = useRef(load);
  useEffect(() => {
    loadRef.current = load;
  });

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    loadRef
      .current(token, controller.signal)
      .then((data) => {
        if (!controller.signal.aborted) setResult({ status: "ok", data });
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        if (error instanceof ApiError && (error.status === 401 || error.status === 403)) {
          expire(error.status === 403 ? "notAdmin" : "expired");
          return;
        }
        setResult((previous) => ({
          status: "error",
          data: previous.data,
          message: error instanceof ApiError ? error.message : "Something went wrong. Try again.",
        }));
      });
    return () => controller.abort();
  }, [token, round, expire, refreshKey]);

  const reload = useCallback(() => {
    setResult((previous) => ({ status: "loading", data: previous.data }));
    setRound((n) => n + 1);
  }, []);

  return { result, reload };
}
