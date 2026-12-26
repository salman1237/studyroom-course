import type { ImportRunItem, ImportSetResult } from "../../api/client";
import { formatNumber } from "../../lib/format";
import type { Tone } from "./common";

/** Names and words for import runs and their sets, shared by the runs pages and the import log (F083, F088, F089). */

export const MODE_NAME: Record<string, string> = {
  all: "Daily sync",
  demo: "Demo papers",
  sets: "Chosen papers",
};

/** "Import now" for a run started from the console (F088), else what kind of run it was. */
export function runName(run: ImportRunItem): string {
  return run.started_from_console ? "Import now" : (MODE_NAME[run.mode] ?? run.mode);
}

const OUTCOME: Record<string, [string, Tone]> = {
  imported: ["Imported", "ok"],
  new_release: ["New release", "ok"],
  made_current: ["Made current", "ok"],
  unchanged: ["Unchanged", "muted"],
  checked: ["Checked", "muted"],
};

export function outcome(set: ImportSetResult): [string, Tone] {
  if (set.outcome === "failed" || set.error !== null) {
    return set.error_kind === "content" ? ["Refused", "warn"] : ["Failed", "bad"];
  }
  return OUTCOME[set.outcome] ?? [set.outcome, "muted"];
}

export function why(set: ImportSetResult): string {
  if (set.error !== null) {
    // the importer's ERROR / WHY / FIX lines, kept as lines (.why is pre-line)
    return set.error_kind === null || set.error_kind === "content"
      ? set.error
      : `${set.error}\nKind: ${set.error_kind}. The next sync tries it again.`;
  }
  if (set.outcome === "unchanged") return "Same release as last sync";
  const counts = `${formatNumber(set.questions)} questions, ${formatNumber(set.held)} held, ${formatNumber(set.bonus)} bonus`;
  return set.release ? `Release ${set.release}: ${counts}` : counts;
}
