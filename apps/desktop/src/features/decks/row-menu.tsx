import { Fragment, type ReactNode } from "react";
import * as Menu from "@radix-ui/react-dropdown-menu";
import { MoreHorizontal } from "lucide-react";
import { cn } from "@/lib/utils";

export type RowMenuItem = {
  label: string;
  icon?: ReactNode;
  onSelect?: () => void;
  disabled?: boolean;
  destructive?: boolean;
  separatorBefore?: boolean;
  /** A small caption above the item that starts a group, such as the list of move destinations. */
  groupLabel?: string;
};

/** An icon-only overflow menu for a tree row, styled like Arc's menus. */
export function RowMenu({ label, items }: { label: string; items: RowMenuItem[] }) {
  return (
    <Menu.Root modal={false}>
      <Menu.Trigger
        aria-label={label}
        tabIndex={-1}
        onClick={(event) => event.stopPropagation()}
        onKeyDown={(event) => event.stopPropagation()}
        className="inline-flex size-7 items-center justify-center rounded-control text-muted transition-colors hover:bg-surface-hover hover:text-foreground data-[state=open]:bg-border-subtle data-[state=open]:text-foreground"
      >
        <MoreHorizontal size={16} strokeWidth={1.75} aria-hidden="true" />
      </Menu.Trigger>
      <Menu.Portal>
        <Menu.Content
          sideOffset={4}
          align="end"
          collisionPadding={12}
          loop
          onClick={(event) => event.stopPropagation()}
          className="z-60 max-h-[var(--radix-dropdown-menu-content-available-height)] min-w-48 overflow-y-auto rounded-panel border bg-surface-raised p-[5px] shadow-[var(--shadow-floating)]"
        >
          {items.map((item, index) => (
            <Fragment key={index}>
              {item.separatorBefore && (
                <Menu.Separator className="-mx-1 my-1 h-px bg-border-subtle" />
              )}
              {item.groupLabel && (
                <Menu.Label className="px-3 pt-1.5 pb-1 text-[11px] font-medium tracking-wide text-muted uppercase">
                  {item.groupLabel}
                </Menu.Label>
              )}
              <Menu.Item
                disabled={item.disabled}
                onSelect={item.onSelect}
                className={cn(
                  "flex min-h-9 cursor-pointer items-center gap-2.5 rounded-control px-3 text-[13px] outline-none data-[disabled]:cursor-default data-[disabled]:opacity-45",
                  item.destructive
                    ? "text-danger data-[highlighted]:bg-danger/10"
                    : "text-foreground data-[highlighted]:bg-surface-hover",
                )}
              >
                <span
                  className={cn(
                    "inline-flex w-[17px]",
                    item.destructive ? "text-danger" : "text-secondary",
                  )}
                  aria-hidden="true"
                >
                  {item.icon}
                </span>
                {item.label}
              </Menu.Item>
            </Fragment>
          ))}
        </Menu.Content>
      </Menu.Portal>
    </Menu.Root>
  );
}
