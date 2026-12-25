import { useState, type FormEvent } from "react";

import { useAuth, type SignInResult } from "../auth/AuthContext";
import { Brand } from "../layout/Brand";

type Refusal = Exclude<SignInResult, { ok: true }>;

export function SignIn() {
  const { state, signIn } = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [refusal, setRefusal] = useState<Refusal | null>(null);
  const notice = state.status === "signedOut" ? state.notice : undefined;

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setRefusal(null);
    const result = await signIn(email.trim(), password);
    setPassword("");
    setBusy(false);
    if (!result.ok) setRefusal(result);
  }

  return (
    <main className="signin">
      <div className="orb orb-a" aria-hidden="true" />
      <div className="orb orb-b" aria-hidden="true" />
      <section className="signin-card rise" aria-labelledby="signin-title">
        <Brand size="large" />
        <div className="stack-6">
          <h1 id="signin-title">Sign in with Campus365</h1>
          <p className="muted">
            Your Campus365 account. Only accounts on the admin list get in; course-service never stores your
            password.
          </p>
        </div>

        {refusal?.kind === "notAdmin" ? (
          <div className="callout callout-warn" role="status">
            <strong>You're signed in, but not an admin yet</strong>
            <span>
              Send this user id to an admin, who adds it to <code>ADMIN_UIDS</code> on the server:
            </span>
            <code className="uid">{refusal.uid ?? "unknown"}</code>
            <button type="button" className="btn btn-ghost" onClick={() => setRefusal(null)}>
              Use another account
            </button>
          </div>
        ) : (
          <form className="stack-14" onSubmit={submit}>
            {notice || refusal?.kind === "error" ? (
              <p className="callout callout-error" role="alert">
                {refusal?.kind === "error" ? refusal.message : notice}
              </p>
            ) : null}
            <label className="field">
              Email
              <input
                type="email"
                name="email"
                autoComplete="username"
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
              />
            </label>
            <label className="field">
              Password
              <input
                type="password"
                name="password"
                autoComplete="current-password"
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
            </label>
            <button type="submit" className="btn btn-primary" disabled={busy}>
              {busy ? "Signing in…" : "Sign in"}
            </button>
          </form>
        )}

        <div className="signin-foot">
          <span>admissionaid.salmandev.io</span>
          <a href="/docs">Public API docs</a>
        </div>
      </section>
    </main>
  );
}
