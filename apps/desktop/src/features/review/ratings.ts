import { Rating } from "@/lib/scheduler";

export const ratings = [
  { rating: Rating.Again, label: "Nochmal", key: "1" },
  { rating: Rating.Hard, label: "Schwer", key: "2" },
  { rating: Rating.Good, label: "Gut", key: "3" },
  { rating: Rating.Easy, label: "Einfach", key: "4" },
] as const;
