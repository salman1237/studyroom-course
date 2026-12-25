import { useState } from "react";
import { NavLink, Outlet } from "react-router";

import { useAuth } from "../auth/AuthContext";
import { Brand } from "./Brand";
import { HealthLine } from "./HealthCard";
import { SECTIONS } from "./sections";

function initials(name: string): string {
  const letters = name
    .split(/[\s._-]+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? "");
  return letters.join("") || "A";
}

export function Shell() {
  const { state, signOut } = useAuth();
  const [open, setOpen] = useState(false);
  if (state.status !== "signedIn") return null;
  const name = state.admin.username ?? "Admin";

  return (
    <div className="shell">
      <a className="skip" href="#main">
        Skip to content
      </a>
      <header className="topbar">
        <Brand />
        <button
          type="button"
          className="btn btn-ghost-dark"
          aria-expanded={open}
          aria-controls="sidebar"
          onClick={() => setOpen((v) => !v)}
        >
          Menu
        </button>
      </header>
      <nav id="sidebar" className={`sidebar${open ? " open" : ""}`} aria-label="Admin sections">
        <div className="sidebar-brand">
          <Brand />
        </div>
        <div className="nav-group">
          <span className="nav-heading">Workspace</span>
          {SECTIONS.map((section) => (
            <NavLink
              key={section.id}
              to={section.path}
              end={section.path === "/"}
              onClick={() => setOpen(false)}
              className={({ isActive }) => `nav-link${isActive ? " active" : ""}`}
            >
              <span className="nav-dot" style={{ backgroundColor: section.dot }} aria-hidden="true" />
              <span>{section.label}</span>
            </NavLink>
          ))}
        </div>
        <div className="side-card">
          <HealthLine />
          <div className="admin-row">
            <div className="avatar" aria-hidden="true">
              {initials(name)}
            </div>
            <div className="admin-text">
              <span className="admin-name">{name}</span>
              <span className="admin-role">Admin</span>
            </div>
            <button type="button" className="link-btn" onClick={() => void signOut()}>
              Sign out
            </button>
          </div>
        </div>
      </nav>
      <main id="main" className="content" tabIndex={-1}>
        <Outlet />
      </main>
    </div>
  );
}
