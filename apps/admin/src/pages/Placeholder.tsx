import type { Section } from "../layout/sections";

/** A section whose feature isn't built yet: says so plainly instead of showing made-up numbers. */
export function Placeholder({ section }: { section: Section }) {
  return (
    <div className="page rise">
      <header className="page-head">
        <h1>{section.label}</h1>
        <p className="muted">{section.blurb}</p>
      </header>
      <section className="card empty">
        <span className="chip chip-indigo">Coming in {section.feature}</span>
        <p>
          This section is being built. Each push to main deploys here, so it appears as soon as it passes.
        </p>
      </section>
    </div>
  );
}
