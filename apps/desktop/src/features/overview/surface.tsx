import type { HTMLAttributes } from "react";
import { cn } from "@/lib/utils";

/** The panel the overview is built from. */
export function Surface({ className, ...props }: HTMLAttributes<HTMLElement>) {
  return (
    <section
      {...props}
      className={cn("flex min-w-0 flex-col rounded-panel border bg-background", className)}
    />
  );
}
