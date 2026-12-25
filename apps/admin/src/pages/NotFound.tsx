import { Link } from "react-router";

export function NotFound() {
  return (
    <div className="page rise">
      <header className="page-head">
        <h1>Page not found</h1>
        <p className="muted">There's nothing at this address.</p>
      </header>
      <Link className="btn btn-primary inline" to="/">
        Go to the overview
      </Link>
    </div>
  );
}
