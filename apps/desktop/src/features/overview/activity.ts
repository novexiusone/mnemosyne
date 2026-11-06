import type { ActivityDay } from "@/lib/types";
import { localDate } from "@/lib/utils";

export function reviewsToday(activity: ActivityDay[]): number {
  const today = localDate(new Date());
  return activity.find((day) => day.date === today)?.count ?? 0;
}
