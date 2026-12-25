export function Brand({ size = "small" }: { size?: "small" | "large" }) {
  return (
    <div className={`brand brand-${size}`}>
      <div className="brand-mark" aria-hidden="true">
        AA
      </div>
      <div className="brand-text">
        <span className="brand-name">Admission Aid</span>
        <span className="brand-sub">Admin console</span>
      </div>
    </div>
  );
}
