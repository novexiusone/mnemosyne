import { useRef, useState, type KeyboardEvent } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { Layers3, Plus, Sparkles, SquarePen, type LucideIcon } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { DeckDialog } from "@/features/decks/deck-dialog";
import { openCardWindow } from "@/features/cards/open-card-window";
import { navItemActiveClass, navItemClass } from "@/features/sidebar/nav-item";
import { useHoverMenu } from "@/features/sidebar/use-hover-menu";
import { Button } from "@/components/arc/button/button";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/arc/popover/popover";
import { cn } from "@/lib/utils";

const CREATE_PATHS = ["/create", "/ai"];

/**
 * The sidebar's "Erstellen" entry. Both sidebar states mount one, because the expanded sidebar stays mounted but inert
 * while collapsed; `visible` closes the menu of the one that goes out of view. `compact` is the icon-only trigger.
 */
export function CreateMenu({ visible, compact = false }: { visible: boolean; compact?: boolean }) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const menu = useHoverMenu({ enabled: visible });
  const [deckDialogOpen, setDeckDialogOpen] = useState(false);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const label = t("Erstellen");
  const triggerProps = {
    ...menu.triggerProps,
    ref: triggerRef,
    "aria-haspopup": "menu" as const,
  };

  return (
    <>
      <Popover open={menu.open} onOpenChange={menu.onOpenChange}>
        {compact ? (
          <PopoverTrigger asChild {...triggerProps}>
            <Button variant="ghost" size="sm" aria-label={label}>
              <Plus size={18} strokeWidth={1.5} aria-hidden="true" />
            </Button>
          </PopoverTrigger>
        ) : (
          <PopoverTrigger
            {...triggerProps}
            className={cn(
              navItemClass,
              "w-full text-left data-[state=open]:bg-surface data-[state=open]:text-foreground",
              CREATE_PATHS.includes(pathname) && navItemActiveClass,
            )}
          >
            <Plus size={20} strokeWidth={1.5} aria-hidden="true" className="shrink-0" />
            <span className="min-w-0 flex-1 truncate">{label}</span>
          </PopoverTrigger>
        )}
        <PopoverContent
          {...menu.contentProps}
          role="menu"
          aria-label={label}
          side={compact ? "bottom" : "right"}
          sideOffset={8}
          onKeyDown={moveFocusWithArrows}
          className="!min-w-36 !p-1.5"
        >
          <CreateMenuItem
            icon={SquarePen}
            label={t("Karte")}
            onSelect={() => {
              menu.onOpenChange(false);
              void openCardWindow();
            }}
          />
          <CreateMenuItem
            icon={Layers3}
            label={t("Deck")}
            onSelect={() => {
              menu.closeWithoutFocusReturn();
              setDeckDialogOpen(true);
            }}
          />
          <CreateMenuItem
            icon={Sparkles}
            label={t("KI")}
            onSelect={() => {
              menu.onOpenChange(false);
              navigate("/ai");
            }}
          />
        </PopoverContent>
      </Popover>
      {/* Lives outside the popover, whose content unmounts as soon as the menu closes. */}
      <DeckDialog
        open={deckDialogOpen}
        onOpenChange={setDeckDialogOpen}
        onCloseAutoFocus={(event) => {
          event.preventDefault();
          triggerRef.current?.focus();
        }}
      />
    </>
  );
}

function CreateMenuItem({
  icon: Icon,
  label,
  onSelect,
}: {
  icon: LucideIcon;
  label: string;
  onSelect: () => void;
}) {
  return (
    <button
      type="button"
      role="menuitem"
      onClick={onSelect}
      className="flex h-9 w-full items-center gap-2.5 rounded-control px-2.5 text-[13px] transition-colors hover:bg-surface-hover focus-visible:bg-surface-muted"
    >
      <Icon size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
      {label}
    </button>
  );
}

function moveFocusWithArrows(event: KeyboardEvent<HTMLDivElement>) {
  const items = Array.from(event.currentTarget.querySelectorAll<HTMLElement>('[role="menuitem"]'));
  const current = items.indexOf(event.target as HTMLElement);
  const targets: Record<string, number> = {
    ArrowDown: (current + 1) % items.length,
    ArrowUp: (current - 1 + items.length) % items.length,
    Home: 0,
    End: items.length - 1,
  };
  const target = targets[event.key];
  if (target === undefined) return;
  event.preventDefault();
  items[target]?.focus();
}
