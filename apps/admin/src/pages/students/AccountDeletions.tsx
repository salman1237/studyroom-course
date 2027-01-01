/** Students' requests to delete their Campus365 account (F118), on the students page: the open ones, oldest first. Their
 * course data is gone already; staff have Campus365 delete the account, then close the request here, which removes the
 * username and uid. */
import { useState } from "react";

import { api, ApiError, type AccountDeletionItem, type AccountDeletionOutcome } from "../../api/client";
import { useAdminApi } from "../../api/useApi";
import { useAuth } from "../../auth/AuthContext";
import { counted, formatDateTime, formatNumber } from "../../lib/format";
import { Badge, LoadView } from "../content/common";
import { confirmationFor } from "./StudentView";

const SHOWN = 20;
/** Waiting this long is marked, and this long marked red, so that no request is forgotten (no time is promised, Q-51). */
const SOON = 7;
const LATE = 21;

function daysWaiting(item: AccountDeletionItem, now: number): number {
  return Math.max(0, Math.floor((now - new Date(item.requested_at).getTime()) / 86_400_000));
}

function Waiting({ days }: { days: number }) {
  const tone = days >= LATE ? "bad" : days >= SOON ? "warn" : "muted";
  return <Badge tone={tone}>{days === 0 ? "today" : `${counted(days, "day")} waiting`}</Badge>;
}

function Row({
  item,
  now,
  onClosed,
}: {
  item: AccountDeletionItem;
  now: number;
  onClosed: (said: string) => void;
}) {
  const { state, expire } = useAuth();
  const [closing, setClosing] = useState<AccountDeletionOutcome | null>(null);
  const [typed, setTyped] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const who = confirmationFor({ uid: item.uid ?? "", username: item.username });

  const submit = async () => {
    if (state.status !== "signedIn" || closing === null || typed !== who || busy) return;
    setBusy(true);
    setError(null);
    try {
      await api.closeAccountDeletion(state.token, item.id, closing, typed);
      onClosed(
        closing === "deleted"
          ? `Closed: ${who}'s account is deleted.`
          : `Closed: ${who} took the request back; the account stays.`,
      );
    } catch (e) {
      if (e instanceof ApiError && (e.status === 401 || e.status === 403)) {
        expire(e.status === 403 ? "notAdmin" : "expired");
        return;
      }
      setError(e instanceof ApiError ? e.message : "Something went wrong. Nothing was changed; try again.");
      setBusy(false);
    }
  };

  return (
    <li className="stack-14 deletion-row">
      <div className="card-head">
        <div className="stack-6">
          <strong>{item.username ?? "No username"}</strong>
          <span className="muted mono">{item.uid}</span>
          <span className="muted">
            Asked {formatDateTime(item.requested_at)},{" "}
            {item.source === "app" ? "in the app" : "on the web page"}
          </span>
        </div>
        <Waiting days={daysWaiting(item, now)} />
      </div>
      {closing === null ? (
        <div className="row-12">
          <button type="button" className="btn btn-danger-light" onClick={() => setClosing("deleted")}>
            Campus365 has deleted it…
          </button>
          <button type="button" className="btn btn-light" onClick={() => setClosing("withdrawn")}>
            Student took it back…
          </button>
        </div>
      ) : (
        <form
          className="stack-14"
          onSubmit={(event) => {
            event.preventDefault();
            void submit();
          }}
        >
          <p className="muted">
            {closing === "deleted"
              ? "Only after Campus365 says the account is gone. Any course data made since the request is deleted too. Can't be undone."
              : "Only when the student has asked to keep the account. The course data deleted with the request doesn't come back."}
          </p>
          <label className="light-field">
            <span>
              Type the {item.username ? "username" : "uid"} to confirm:{" "}
              <span className="mono strong">{who}</span>
            </span>
            <input
              type="text"
              value={typed}
              autoComplete="off"
              spellCheck={false}
              autoFocus
              onChange={(event) => setTyped(event.target.value)}
            />
          </label>
          {error ? (
            <p role="alert" className="error-text">
              {error}
            </p>
          ) : null}
          <div className="row-12">
            <button
              type="button"
              className="btn btn-light"
              disabled={busy}
              onClick={() => {
                setClosing(null);
                setTyped("");
                setError(null);
              }}
            >
              Cancel
            </button>
            <button type="submit" className="btn btn-danger" disabled={busy || typed !== who}>
              {busy ? "Closing…" : "Close the request"}
            </button>
          </div>
        </form>
      )}
    </li>
  );
}

export function AccountDeletions({ round, onClosed }: { round: number; onClosed: (said: string) => void }) {
  const loaded = useAdminApi(api.accountDeletions("open", 1, SHOWN), round);
  const [now] = useState(() => Date.now());
  return (
    <section className="card stack-14" aria-labelledby="account-deletions-title">
      <div className="stack-6">
        <h2 id="account-deletions-title">Account deletion requests</h2>
        <span className="muted">
          These students asked for their Campus365 account to be deleted. Their course data is gone already.
          Ask Campus365 to delete the account, then close the request here.
        </span>
      </div>
      <LoadView loaded={loaded} what="the requests">
        {(data) =>
          data.total === 0 ? (
            <p className="muted">None waiting.</p>
          ) : (
            <>
              <ul className="plain-rows">
                {data.items.map((item) => (
                  <Row key={item.id} item={item} now={now} onClosed={onClosed} />
                ))}
              </ul>
              {data.total > data.items.length ? (
                <span className="muted">
                  The oldest {formatNumber(data.items.length)} of {formatNumber(data.total)}.
                </span>
              ) : null}
            </>
          )
        }
      </LoadView>
    </section>
  );
}
