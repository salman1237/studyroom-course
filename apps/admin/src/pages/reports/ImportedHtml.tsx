/** A field of a question exactly as the importer stored it.
 *
 * The bundle's HTML was rebuilt by the importer from an allow-list (app/importer/html_clean.py, Content_Pipeline §3):
 * text re-escaped, only listed elements and checked attributes, images only as data: URIs, no scripts, links or
 * styles. The console's Content-Security-Policy (script-src 'self', no inline) is a second guard: an injected handler
 * or javascript: URL could not run. Maths stays as the importer wrote it: <tex> with its LaTeX source. */
import type { ReportedField } from "../../api/client";

export function ImportedHtml({ field, className = "" }: { field: ReportedField; className?: string }) {
  return (
    <div className={`imported ${className}`}>
      <div dangerouslySetInnerHTML={{ __html: field.html }} />
      {field.latex_ok ? null : (
        <span className="badge badge-warn">A formula is kept as MathML: it couldn't be converted</span>
      )}
    </div>
  );
}

export function ImportedSvg({ svg }: { svg: string }) {
  // the same allow-list covers inline <svg> diagrams: shapes and text only
  return <div className="imported imported-svg" dangerouslySetInnerHTML={{ __html: svg }} />;
}
