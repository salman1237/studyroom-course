/** The console's sections, in sidebar order (approved design, F081-F087). */
export interface Section {
  id: string;
  path: string;
  label: string;
  dot: string;
  feature: string;
  blurb: string;
}

export const SECTIONS: readonly Section[] = [
  {
    id: "overview",
    path: "/",
    label: "Overview",
    dot: "#818CF8",
    feature: "F082",
    blurb: "Students, attempts and content at a glance.",
  },
  {
    id: "content",
    path: "/content",
    label: "Courses & papers",
    dot: "#A78BFA",
    feature: "F083",
    blurb: "Courses, imported papers, import runs and the ranked list.",
  },
  {
    id: "reports",
    path: "/reports",
    label: "Question reports",
    dot: "#F59E0B",
    feature: "F084",
    blurb: "Reports from students on questions, with a preview and how many attempts they touch.",
  },
  {
    id: "students",
    path: "/students",
    label: "Students",
    dot: "#38BDF8",
    feature: "F085",
    blurb: "Find a student, see their course data, and handle deletion requests.",
  },
  {
    id: "insights",
    path: "/insights",
    label: "Question insights",
    dot: "#FB7185",
    feature: "F135",
    blurb: "Which questions students do well and badly on, in the papers and the question bank.",
  },
  {
    id: "guide",
    path: "/guide",
    label: "University guide",
    dot: "#4ADE80",
    feature: "F086",
    blurb: "Edit the university admission guide the app shows.",
  },
  {
    id: "docs",
    path: "/docs",
    label: "API docs",
    dot: "#F472B6",
    feature: "F087",
    blurb: "course-service's endpoints, from the committed contract.",
  },
];
