import { useState, type CSSProperties, type KeyboardEvent, type ReactNode, type Ref } from "react";
import { ChevronRight } from "lucide-react";
import { motion, useReducedMotion } from "motion/react";
import { motionTokens } from "@/components/arc/motion-tokens";
import { DropIndicator } from "@/features/decks/drop-indicator";
import { InlineName } from "@/features/decks/inline-name";
import { LIBRARY_COLUMNS, rowIndent } from "@/features/decks/library-layout";
import type { DragSourceProps, DropHint, DropTargetProps } from "@/features/decks/use-library-drag";
import { cn } from "@/lib/utils";

/** A row is 40px plus the 2px gap above it; both collapse together, so nothing snaps when a row leaves. */
const ROW_HEIGHT = 42;
const still = { duration: 0 } as const;
const fadeIn = {
  duration: motionTokens.duration.fast,
  ease: [...motionTokens.ease.enter],
} as const;
const fadeOut = {
  duration: motionTokens.duration.instant,
  ease: [...motionTokens.ease.standard],
} as const;

/** Lets a row grow and fade in when its folder opens, and collapse when it closes. */
export function LibraryRowShell({ delay, children }: { delay: number; children: ReactNode }) {
  const reduced = useReducedMotion() ?? false;
  return (
    <motion.div
      role="none"
      className="relative min-w-0"
      layout={reduced ? false : "position"}
      initial={reduced ? false : { height: 0, opacity: 0, overflow: "hidden" }}
      animate={{
        height: ROW_HEIGHT,
        opacity: 1,
        transitionEnd: { overflow: "visible" },
        transition: reduced
          ? still
          : { height: motionTokens.spring.smooth, opacity: { ...fadeIn, delay } },
      }}
      exit={
        reduced
          ? { opacity: 0, transition: still }
          : {
              height: 0,
              opacity: 0,
              overflow: "hidden",
              transition: { height: motionTokens.spring.smooth, opacity: fadeOut },
            }
      }
      transition={reduced ? still : { layout: motionTokens.spring.smooth }}
    >
      {children}
    </motion.div>
  );
}

function CountCell({ value, tone }: { value: number; tone: string }) {
  return (
    <span className={cn("text-center text-[13px] tabular-nums", value ? tone : "text-muted")}>
      {value}
    </span>
  );
}

export type RowCounts = { new_count: number; learning_count: number; due_count: number };

export function LibraryRow({
  id,
  depth,
  name,
  detail,
  icon,
  counts,
  actions,
  disclosure,
  focusable,
  receiving,
  dragging,
  hint,
  rowRef,
  dragProps,
  dropProps,
  onRename,
  onActivate,
  onKeyDown,
  onFocus,
}: {
  id: string;
  depth: number;
  name: string;
  detail: ReactNode;
  icon: ReactNode;
  counts: RowCounts;
  actions: ReactNode;
  /** `undefined` for decks; folders always show the chevron, even when empty. */
  disclosure?: { expanded: boolean };
  focusable: boolean;
  receiving: boolean;
  dragging: boolean;
  hint: DropHint | null;
  rowRef: Ref<HTMLDivElement>;
  dragProps: DragSourceProps;
  dropProps: DropTargetProps;
  onRename: (name: string) => void;
  onActivate: () => void;
  onKeyDown: (event: KeyboardEvent<HTMLDivElement>) => void;
  onFocus: () => void;
}) {
  const reduced = useReducedMotion() ?? false;
  const [renaming, setRenaming] = useState(false);
  return (
    <div
      ref={rowRef}
      role="treeitem"
      aria-level={depth}
      aria-expanded={disclosure?.expanded}
      tabIndex={focusable ? 0 : -1}
      {...dragProps}
      {...dropProps}
      // A draggable parent would drag the row instead of selecting text in the name field.
      draggable={dragProps.draggable && !renaming}
      onClick={onActivate}
      onKeyDown={onKeyDown}
      onFocus={(event) => {
        if (event.target === event.currentTarget) onFocus();
      }}
      className={cn(
        LIBRARY_COLUMNS,
        "group relative mt-0.5 h-10 cursor-pointer rounded-control pr-1 transition-colors duration-(--duration-fast) outline-none hover:bg-surface-hover focus-visible:ring-2 focus-visible:ring-accent-strong",
        receiving && "bg-accent-subtle ring-2 ring-accent ring-inset",
        dragging && "opacity-40",
      )}
    >
      <DropIndicator hint={hint} id={id} />
      <div
        className="flex min-w-0 items-center gap-1 pl-2"
        style={{ marginLeft: rowIndent(depth) } as CSSProperties}
      >
        <motion.span
          aria-hidden="true"
          className="grid size-4 flex-none place-items-center text-muted"
          initial={false}
          animate={{ rotate: disclosure?.expanded ? 90 : 0 }}
          transition={reduced ? still : motionTokens.spring.snappy}
        >
          {disclosure && <ChevronRight size={14} strokeWidth={1.9} />}
        </motion.span>
        {icon}
        <InlineName
          name={name}
          emphasized={Boolean(disclosure)}
          onOpen={onActivate}
          onRename={onRename}
          onEditingChange={setRenaming}
        />
        <span className="ml-1.5 flex flex-none items-center gap-1.5 text-xs text-muted">
          {detail}
        </span>
      </div>
      <CountCell value={counts.new_count} tone="font-medium text-info" />
      <CountCell value={counts.learning_count} tone="font-medium text-danger" />
      <CountCell value={counts.due_count} tone="font-medium text-success" />
      {actions}
    </div>
  );
}
