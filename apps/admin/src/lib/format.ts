/** Dates and numbers as the console shows them: times in Dhaka (the students' time zone), English labels. */
export const DHAKA = "Asia/Dhaka";

const number = new Intl.NumberFormat("en-GB");
const dayMonth = new Intl.DateTimeFormat("en-GB", { timeZone: "UTC", day: "numeric", month: "short" });
const weekdayLong = new Intl.DateTimeFormat("en-GB", {
  timeZone: DHAKA,
  weekday: "long",
  day: "numeric",
  month: "long",
});
const dateTime = new Intl.DateTimeFormat("en-GB", {
  timeZone: DHAKA,
  day: "numeric",
  month: "short",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
});
const hourIn = new Intl.DateTimeFormat("en-GB", { timeZone: DHAKA, hour: "numeric", hourCycle: "h23" });

export function formatNumber(value: number): string {
  return number.format(value);
}

/** "1 attempt", "3 attempts": the count and the word in the right number. */
export function counted(value: number, one: string, many = `${one}s`): string {
  return `${number.format(value)} ${value === 1 ? one : many}`;
}

/** A calendar date "2026-12-25" (already a Dhaka day) as "25 Dec". */
export function formatDay(isoDate: string): string {
  return dayMonth.format(new Date(`${isoDate}T00:00:00Z`));
}

/** An instant as "25 Dec, 18:00" in Dhaka time. */
export function formatDateTime(iso: string): string {
  return dateTime.format(new Date(iso));
}

export function formatToday(iso: string): string {
  return weekdayLong.format(new Date(iso));
}

export function greeting(iso: string): string {
  const hour = Number(hourIn.format(new Date(iso)));
  if (hour < 5) return "Good evening";
  if (hour < 12) return "Good morning";
  if (hour < 17) return "Good afternoon";
  return "Good evening";
}

/** What a subject is called in the console: its id in words ("higher_math" → "Higher math"). */
export function subjectName(id: string): string {
  const words = id.replaceAll("_", " ");
  return words.charAt(0).toUpperCase() + words.slice(1);
}
