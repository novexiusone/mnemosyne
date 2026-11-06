import { useRef, useState, type ReactNode } from "react";
import { ChevronDown } from "lucide-react";
import { cn } from "@/lib/utils";

/** Starts closed. Closing only hides the content, so what was typed stays; opening focuses its input. */
export function CollapsibleSection({ label, children }: { label: string; children: ReactNode }) {
  const [open, setOpen] = useState(false);
  const section = useRef<HTMLElement>(null);

  function toggle() {
    setOpen(!open);
    if (open) return;
    requestAnimationFrame(() => {
      section.current?.querySelector("input")?.focus({ preventScroll: true });
      section.current?.scrollIntoView({ block: "nearest" });
    });
  }

  return (
    <section ref={section} className="flex flex-none scroll-mb-4 flex-col gap-1.5">
      <button
        type="button"
        aria-expanded={open}
        onClick={toggle}
        className="flex w-fit items-center gap-1 rounded-control py-0.5 pr-1.5 text-[13px] font-medium text-secondary transition-colors hover:text-foreground"
      >
        <ChevronDown
          size={14}
          strokeWidth={2}
          aria-hidden="true"
          className={cn("transition-transform", !open && "-rotate-90")}
        />
        {label}
      </button>
      <div className={open ? undefined : "hidden"}>{children}</div>
    </section>
  );
}
