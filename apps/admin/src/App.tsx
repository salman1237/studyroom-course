import { Route, Routes, useLocation } from "react-router";

import { useAuth } from "./auth/AuthContext";
import { SECTIONS } from "./layout/sections";
import { Shell } from "./layout/Shell";
import { Content } from "./pages/Content";
import { NotFound } from "./pages/NotFound";
import { Overview } from "./pages/Overview";
import { Placeholder } from "./pages/Placeholder";
import { Guide } from "./pages/Guide";
import { Reports } from "./pages/Reports";
import { SignIn } from "./pages/SignIn";
import { Students } from "./pages/Students";
import { Unavailable } from "./pages/Unavailable";

export function App() {
  const { state } = useAuth();
  const { pathname } = useLocation();
  const docs = SECTIONS.find((section) => section.id === "docs");
  // The API docs are public (F087): they open without signing in.
  if (
    state.status !== "signedIn" &&
    docs &&
    (pathname === docs.path || pathname.startsWith(`${docs.path}/`))
  ) {
    return (
      <main className="public">
        <Placeholder section={docs} />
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
          ) : (
            <Route
              key={section.id}
              path={section.path.slice(1)}
              element={<Placeholder section={section} />}
            />
          ),
        )}
        <Route path="*" element={<NotFound />} />
      </Route>
    </Routes>
  );
}
