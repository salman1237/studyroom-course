/** The public page that asks for an account to be deleted without the app (F118), as Google Play requires of an app in
 * which accounts are made. In English and Bangla. The Campus365 sign-in only proves whose account it is: course-service
 * passes it to Campus365, closes that session again and keeps neither the email nor the password. */
import { useEffect, useRef, useState, type FormEvent } from "react";

import { api, ApiError } from "../api/client";

type Words = { en: string; bn: string };

/** Answers after which nothing was deleted for certain. Any other failure may have come after the deletion. */
const NOTHING_DONE: Record<string, Words> = {
  credentials_invalid: {
    en: "The email or password isn't right. Nothing was deleted.",
    bn: "ইমেইল বা পাসওয়ার্ড ঠিক হয়নি। কিছুই মোছা হয়নি।",
  },
  validation_error: {
    en: "The email or password isn't right. Nothing was deleted.",
    bn: "ইমেইল বা পাসওয়ার্ড ঠিক হয়নি। কিছুই মোছা হয়নি।",
  },
  too_many_tries: {
    en: "Too many wrong sign-ins just now. Nothing was deleted. Try again in a minute.",
    bn: "এইমাত্র অনেকবার ভুল সাইন ইন হয়েছে। কিছুই মোছা হয়নি। এক মিনিট পরে আবার চেষ্টা করুন।",
  },
  identity_unavailable: {
    en: "Campus365 can't check the sign-in right now. Nothing was deleted. Try again in a few minutes.",
    bn: "Campus365 এখন সাইন ইন যাচাই করতে পারছে না। কিছুই মোছা হয়নি। কয়েক মিনিট পরে আবার চেষ্টা করুন।",
  },
  db_unavailable: {
    en: "This can't be done right now. Nothing was deleted. Try again in a few minutes.",
    bn: "এখন এটা করা যাচ্ছে না। কিছুই মোছা হয়নি। কয়েক মিনিট পরে আবার চেষ্টা করুন।",
  },
};
const NOT_SURE: Words = {
  en: "No answer came back. Your request may have arrived all the same, and your course data may be deleted already. Send it again to be sure: asking twice does no harm.",
  bn: "কোনো উত্তর আসেনি। অনুরোধটা হয়তো তবু পৌঁছে গেছে, আর আপনার কোর্সের তথ্য হয়তো মুছেও গেছে। নিশ্চিত হতে আবার পাঠান: দুবার পাঠালে কোনো ক্ষতি নেই।",
};

function refusal(error: unknown): Words {
  return (error instanceof ApiError ? NOTHING_DONE[error.code] : undefined) ?? NOT_SURE;
}

export function DeleteAccount() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [sure, setSure] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<{ en: string; bn: string } | null>(null);
  const [done, setDone] = useState(false);

  useEffect(() => {
    const before = document.title;
    document.title = "Admission Aid · Delete your account";
    return () => {
      document.title = before;
    };
  }, []);

  const doneRef = useRef<HTMLElement>(null);
  useEffect(() => {
    if (done) doneRef.current?.focus(); // the form is gone: read the outcome out, and bring it into view
  }, [done]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy || !sure) return;
    setBusy(true);
    setError(null);
    try {
      await api.deleteAccount(email.trim(), password);
      setEmail("");
      setDone(true);
    } catch (e) {
      setError(refusal(e));
    }
    setPassword("");
    setBusy(false);
  }

  return (
    <div className="page delete-account">
      <header className="page-head">
        <h1>
          Delete your account <span lang="bn">· অ্যাকাউন্ট মুছুন</span>
        </h1>
        <p className="muted">
          For students of Admission Aid, the admission test app by Campus365. You can also do this in the app:
          Settings → Delete my account.
        </p>
        <p className="muted" lang="bn">
          Campus365-এর ভর্তি প্রস্তুতির অ্যাপ Admission Aid-এর শিক্ষার্থীদের জন্য। অ্যাপ থেকেও করা যায়: সেটিংস → আমার
          অ্যাকাউন্ট মোছো।
        </p>
      </header>

      <section className="card stack-14" aria-labelledby="what-title">
        <h2 id="what-title">
          What is deleted <span lang="bn">· কী কী মোছা হয়</span>
        </h2>
        <ul className="plain-list">
          <li>
            <strong>At once, on our server:</strong> your mocks and practice with every answer, your marks and
            progress, the questions you reported, and your student record. This can't be undone. What is on
            your phone goes when you sign out in the app or uninstall it.
          </li>
          <li>
            <strong>After that:</strong> your Campus365 account itself. We pass your request to Campus365, who
            delete it. Then you can't use it anywhere in Campus365 any more.
          </li>
          <li>
            <strong>What stays:</strong> the date of your request and a code that can't show who you are, as
            proof that it was done. Until the account is deleted we also keep your Campus365 user id and
            username, to know which account it is.
          </li>
        </ul>
        <ul className="plain-list" lang="bn">
          <li>
            <strong>সঙ্গে সঙ্গে, আমাদের সার্ভার থেকে:</strong> আপনার সব মক ও অনুশীলন, প্রতিটা উত্তর, নম্বর, অগ্রগতি,
            রিপোর্ট করা প্রশ্ন আর শিক্ষার্থী হিসেবে রেকর্ড। এটা আর ফেরানো যায় না। ফোনে যা আছে তা মুছবে অ্যাপে সাইন আউট
            করলে বা অ্যাপটা আনইনস্টল করলে।
          </li>
          <li>
            <strong>তারপর:</strong> আপনার Campus365 অ্যাকাউন্ট। আমরা অনুরোধটা Campus365-কে পৌঁছে দিই, তারা
            অ্যাকাউন্ট মুছে দেয়। এরপর Campus365-এর কোথাও আর ব্যবহার করতে পারবেন না।
          </li>
          <li>
            <strong>যা থাকে:</strong> অনুরোধের তারিখ আর এমন একটা কোড, যা থেকে আপনাকে চেনা যায় না; কাজটা হয়েছে
            তার প্রমাণ হিসেবে। অ্যাকাউন্ট না মোছা পর্যন্ত আপনার Campus365 ইউজার আইডি ও ইউজারনেমও রাখি, কোন অ্যাকাউন্ট
            তা জানার জন্য।
          </li>
        </ul>
      </section>

      {done ? (
        <section className="ok-line stack-6" role="status" tabIndex={-1} ref={doneRef}>
          <strong>Your request is in. Your course data is deleted.</strong>
          <span>We pass it to Campus365, who delete the account. You don't need to do anything else.</span>
          <span lang="bn">
            অনুরোধ জমা হয়েছে, আপনার কোর্সের তথ্য মুছে গেছে। আমরা এটা Campus365-কে পৌঁছে দিই, তারা অ্যাকাউন্টটা মুছে
            দেয়। আপনাকে আর কিছু করতে হবে না।
          </span>
        </section>
      ) : (
        <form className="card stack-14 danger-card" onSubmit={submit} aria-labelledby="form-title">
          <div className="stack-6">
            <h2 id="form-title">
              Show that the account is yours <span lang="bn">· অ্যাকাউন্টটা আপনার কি না দেখান</span>
            </h2>
            <p className="muted">
              Sign in with your Campus365 email and password. They go through our server to Campus365 once and
              are never kept. Forgot the password? Get a new one first, with "Forgot password?" in the app.
              Signed up with Google? Delete the account in the app, or set a password there first (Settings →
              Set a password).
            </p>
            <p className="muted" lang="bn">
              আপনার Campus365 ইমেইল ও পাসওয়ার্ড দিন। এগুলো আমাদের সার্ভার হয়ে একবার Campus365-এ যায়, কোথাও রাখা
              হয় না। পাসওয়ার্ড মনে না থাকলে আগে অ্যাপের "পাসওয়ার্ড ভুলে গেছো?" থেকে নতুন পাসওয়ার্ড নিন। Google দিয়ে
              অ্যাকাউন্ট খুলে থাকলে অ্যাপ থেকেই মুছুন, নয়তো আগে সেখানে একটা পাসওয়ার্ড দিন (সেটিংস → পাসওয়ার্ড দাও)।
            </p>
          </div>
          {error ? (
            <p role="alert" className="error-text">
              {error.en} <span lang="bn">{error.bn}</span>
            </p>
          ) : null}
          <label className="light-field">
            <span>
              Email / <span lang="bn">ইমেইল</span>
            </span>
            <input
              type="email"
              name="email"
              autoComplete="username"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
          </label>
          <label className="light-field">
            <span>
              Password / <span lang="bn">পাসওয়ার্ড</span>
            </span>
            <input
              type="password"
              name="password"
              autoComplete="current-password"
              required
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
          </label>
          <label className="check-field">
            <input type="checkbox" checked={sure} onChange={(e) => setSure(e.target.checked)} />
            <span>
              Delete my course data now and my Campus365 account after that.{" "}
              <span lang="bn">এখনই আমার কোর্সের তথ্য আর তারপর আমার Campus365 অ্যাকাউন্ট মুছে দিন।</span>
            </span>
          </label>
          <div>
            <button type="submit" className="btn btn-danger" disabled={busy || !sure}>
              {busy ? (
                <>
                  Sending… <span lang="bn">পাঠানো হচ্ছে…</span>
                </>
              ) : (
                <>
                  Delete my account <span lang="bn">· আমার অ্যাকাউন্ট মুছুন</span>
                </>
              )}
            </button>
          </div>
        </form>
      )}
    </div>
  );
}
