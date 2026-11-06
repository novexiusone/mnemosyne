import { Folder, Layers3 } from "lucide-react";
import { lucideByName } from "@/features/decks/icon-catalog";
import { cn } from "@/lib/utils";

/** Renders a stored deck or folder icon: `lucide:<Name>`, an emoji, or the kind's default. */
export function EntityIcon({
  icon,
  kind = "deck",
  className,
}: {
  icon?: string;
  kind?: "deck" | "folder";
  className?: string;
}) {
  const Fallback = kind === "folder" ? Folder : Layers3;
  if (icon?.startsWith("lucide:")) {
    const Icon = lucideByName[icon.slice("lucide:".length)] ?? Fallback;
    return (
      <Icon className={cn("size-4 shrink-0", className)} strokeWidth={1.75} aria-hidden="true" />
    );
  }
  if (icon)
    return (
      <span
        className={cn("w-4 shrink-0 text-center text-base leading-none", className)}
        aria-hidden="true"
      >
        {icon}
      </span>
    );
  return (
    <Fallback className={cn("size-4 shrink-0", className)} strokeWidth={1.75} aria-hidden="true" />
  );
}
