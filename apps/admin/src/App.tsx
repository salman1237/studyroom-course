import { Suspense, lazy } from "react";
import { Link, Route, Routes, useLocation } from "react-router";

import { useAuth } from "./auth/AuthContext";
import { SECTIONS } from "./layout/sections";
import { Shell } from "./layout/Shell";
import { Brand } from "./layout/Brand";
import { Content } from "./pages/Content";
import { DeleteAccount } from "./pages/DeleteAccount";
import { Insights } from "./pages/Insights";
import { NotFound } from "./pages/NotFound";
import { Overview } from "./pages/Overview";
import { Guide } from "./pages/Guide";
import { Reports } from "./pages/Reports";
import { SignIn } from "./pages/SignIn";
import { Students } from "./pages/Students";
import { Unavailable } from "./pages/Unavailable";

// The API docs carry the whole contract (about 200 kB), so they load only when opened.
const ApiDocs = lazy(() => import("./pages/ApiDocs").then((module) => ({ default: module.ApiDocs })));

function Docs() {
  return (
    <Suspense
      fallback={
        <div className="splash" role="status">
          Loading the API docs…
        </div>
      }
    >
      <ApiDocs />
    </Suspense>
  );
}

export function App() {
  const { state } = useAuth();
  const { pathname } = useLocation();
  // Public, for students (F118): whoever is signed in to the console, and without a sign-in.
  if (pathname.replace(/\/+$/, "") === "/delete-account") {
    return (
      <main className="public">
        <DeleteAccount />
      </main>
    );
  }
  const docs = SECTIONS.find((section) => section.id === "docs");
  // The API docs are public (F087): they open without signing in.
  if (
    state.status !== "signedIn" &&
    docs &&
    (pathname === docs.path || pathname.startsWith(`${docs.path}/`))
  ) {
    return (
      <main className="public">
        <header className="public-head">
          <Brand />
          <Link className="btn btn-light small" to="/">
            Console sign-in
          </Link>
        </header>
        <Docs />
      </main>
    );
  }
  if (state.status === "checking") {
    return (
      <div className="splash" role="status">
        Checking your session…
      </div>
    );
  }
  if (state.status === "unavailable") return <Unavailable message={state.message} />;
  if (state.status === "signedOut") return <SignIn />;
  return (
    <Routes>
      <Route element={<Shell />}>
        {SECTIONS.map((section) =>
          section.path === "/" ? (
            <Route key={section.id} index element={<Overview />} />
          ) : section.id === "content" ? (
            <Route key={section.id} path="content/*" element={<Content />} />
          ) : section.id === "reports" ? (
            <Route key={section.id} path="reports/:reportId?" element={<Reports />} />
          ) : section.id === "guide" ? (
            <Route key={section.id} path="guide/*" element={<Guide />} />
          ) : section.id === "students" ? (
            <Route key={section.id} path="students/:uid?" element={<Students />} />
          ) : section.id === "insights" ? (
            <Route key={section.id} path="insights" element={<Insights />} />
          ) : section.id === "docs" ? (
            <Route key={section.id} path="docs/*" element={<Docs />} />
          ) : (
            <Route key={section.id} path={section.path.slice(1)} element={<NotFound />} />
          ),
        )}
        <Route path="*" element={<NotFound />} />
      </Route>
    </Routes>
  );
}
