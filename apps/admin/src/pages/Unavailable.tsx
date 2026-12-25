import { useAuth } from "../auth/AuthContext";
import { Brand } from "../layout/Brand";

/** A saved session couldn't be checked because a service is down. Retry, or sign out (which also ends the
 * Campus365 session, so no token is left behind). */
export function Unavailable({ message }: { message: string }) {
  const { retry, signOut } = useAuth();
  return (
    <main className="signin">
      <section className="signin-card rise" aria-labelledby="unavailable-title">
        <Brand size="large" />
        <div className="stack-6">
          <h1 id="unavailable-title">Can't check your session</h1>
          <p className="callout callout-error" role="alert">
            {message}
          </p>
        </div>
        <div className="row-12">
          <button type="button" className="btn btn-primary" onClick={retry}>
            Try again
          </button>
          <button type="button" className="btn btn-ghost" onClick={() => void signOut()}>
            Sign out
          </button>
        </div>
      </section>
    </main>
  );
}
