import { createContext, use, useCallback, useEffect, useMemo, useState, type ReactNode } from "react";

import { api, ApiError, type AdminMe } from "../api/client";
import { clearToken, loadToken, saveToken } from "./storage";

export type AuthState =
  | { status: "checking" }
  /** A session is saved but couldn't be checked (course-service or Campus365 down): offer a retry. */
  | { status: "unavailable"; message: string }
  | { status: "signedOut"; notice?: string }
  | { status: "signedIn"; token: string; admin: AdminMe };

/** What a sign-in attempt ended with, for the sign-in form to show. */
export type SignInResult =
  | { ok: true }
  | { ok: false; kind: "notAdmin"; uid: string | null }
  | { ok: false; kind: "error"; message: string };

interface AuthValue {
  state: AuthState;
  signIn: (email: string, password: string) => Promise<SignInResult>;
  signOut: () => Promise<void>;
  /** Check the saved session again (after "unavailable"). */
  retry: () => void;
  /** A route answered 401 (the token is no longer good) or 403 (no longer an admin): back to sign-in. */
  expire: (reason?: "expired" | "notAdmin") => void;
}

const AuthContext = createContext<AuthValue | null>(null);

const EXPIRED = "Your session ended. Sign in again.";
const NOT_ADMIN = "This account is no longer on the admin list. Ask an admin if you still need access.";

export function AuthProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<AuthState>(() =>
    loadToken() ? { status: "checking" } : { status: "signedOut" },
  );

  const [checks, setChecks] = useState(0);

  useEffect(() => {
    const token = loadToken();
    if (!token) return;
    const controller = new AbortController();
    api
      .me(token, controller.signal)
      .then((admin) => {
        if (!controller.signal.aborted) setState({ status: "signedIn", token, admin });
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        if (error instanceof ApiError && (error.status === 401 || error.status === 403)) {
          clearToken();
          setState({ status: "signedOut", notice: EXPIRED });
        } else {
          // course-service or Campus365 is down: keep the session and offer a retry.
          setState({
            status: "unavailable",
            message: error instanceof ApiError ? error.message : "Something went wrong. Try again.",
          });
        }
      });
    return () => controller.abort();
  }, [checks]);

  const retry = useCallback(() => {
    setState({ status: "checking" });
    setChecks((n) => n + 1);
  }, []);

  const signIn = useCallback(async (email: string, password: string): Promise<SignInResult> => {
    try {
      const session = await api.signIn(email, password);
      saveToken(session.token);
      setState({
        status: "signedIn",
        token: session.token,
        admin: { uid: session.uid, username: session.username },
      });
      return { ok: true };
    } catch (error) {
      if (error instanceof ApiError && error.code === "not_admin") {
        const uid = typeof error.details["uid"] === "string" ? error.details["uid"] : null;
        return { ok: false, kind: "notAdmin", uid };
      }
      return {
        ok: false,
        kind: "error",
        message: error instanceof ApiError ? error.message : "Something went wrong. Try again.",
      };
    }
  }, []);

  const signOut = useCallback(async () => {
    const token = state.status === "signedIn" ? state.token : loadToken();
    clearToken();
    setState({ status: "signedOut" });
    if (token) {
      try {
        await api.signOut(token);
      } catch {
        // Already forgotten here; Campus365 ends the token on its own.
      }
    }
  }, [state]);

  const expire = useCallback((reason: "expired" | "notAdmin" = "expired") => {
    clearToken();
    setState({ status: "signedOut", notice: reason === "notAdmin" ? NOT_ADMIN : EXPIRED });
  }, []);

  const value = useMemo(
    () => ({ state, signIn, signOut, expire, retry }),
    [state, signIn, signOut, expire, retry],
  );
  return <AuthContext value={value}>{children}</AuthContext>;
}

export function useAuth(): AuthValue {
  const value = use(AuthContext);
  if (!value) throw new Error("useAuth outside AuthProvider");
  return value;
}
