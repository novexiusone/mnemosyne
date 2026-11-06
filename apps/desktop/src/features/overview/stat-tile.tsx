import { cn } from "@/lib/utils";

/** One figure with its label; both overview cards use a row of these, so they line up. */
export function StatTile({
  label,
  value,
  suffix,
  tone,
}: {
  label: string;
  value: string | number;
  suffix?: string;
  tone?: string;
}) {
  return (
    <div className="flex flex-col-reverse gap-0.5 rounded-control bg-surface-muted px-3 py-2.5">
      <dt className="truncate text-xs text-muted">{label}</dt>
      <dd className={cn("text-xl font-semibold tabular-nums", tone)}>
        {value}
        {suffix && <span className="text-sm font-medium text-muted">{suffix}</span>}
      </dd>
    </div>
  );
}
