import type { DropHint } from "@/features/decks/use-library-drag";
import { cn } from "@/lib/utils";

/** The insertion line drawn on the edge of the row a dragged item would land next to. */
export function DropIndicator({ hint, id }: { hint: DropHint | null; id: string }) {
  if (hint?.id !== id || hint.edge === "inside") return null;
  return (
    <span
      aria-hidden="true"
      className={cn(
        "pointer-events-none absolute inset-x-2 z-10 h-0.5 rounded-full bg-accent",
        hint.edge === "before" ? "-top-px" : "-bottom-px",
      )}
    />
  );
}
