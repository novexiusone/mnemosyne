import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

function locale() {
  return document.documentElement.lang === "en" ? "en-US" : "de-DE";
}

/** The calendar date in local time as YYYY-MM-DD, the format of the activity log. */
export function localDate(date: Date): string {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

export function formatDate(timestamp: number): string {
  return new Intl.DateTimeFormat(locale(), { dateStyle: "medium" }).format(timestamp);
}

export function formatInterval(timestamp: number, from = Date.now()): string {
  const english = locale() === "en-US";
  const minutes = Math.max(0, Math.round((timestamp - from) / 60_000));
  if (minutes < 60) return `${Math.max(1, minutes)} ${english ? "min" : "Min."}`;
  const days = minutes / 1440;
  if (days < 1) return `${Math.round(minutes / 60)} ${english ? "hr" : "Std."}`;
  if (days < 30) return `${Math.round(days)} ${english ? "days" : "Tage"}`;
  const number = (value: number) =>
    english ? value.toFixed(1) : value.toFixed(1).replace(".", ",");
  if (days < 365) return `${number(days / 30.44)} ${english ? "months" : "Monate"}`;
  return `${number(days / 365.25)} ${english ? "years" : "Jahre"}`;
}

export function stripMarkdown(value: string): string {
  return value
    .replace(/\{\{c\d+::(.*?)(?:::[^}]*)?\}\}/g, "$1")
    .replace(/[*_`#>[\]]/g, "")
    .replace(/\((.*?)\)/g, "")
    .trim();
}
