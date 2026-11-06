import { useState } from "react";
import { NavLink, useNavigate } from "react-router-dom";
import { Home, Layers3, PanelLeftClose, PanelLeftOpen } from "lucide-react";
import { api } from "@/lib/tauri";
import type { Dashboard, Deck } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useTheme } from "@/components/theme-provider";
import { useI18n } from "@/features/settings/i18n";
import { CreateMenu } from "@/features/sidebar/create-menu";
import { NavItem } from "@/features/sidebar/nav-item";
import { SidebarFavorites } from "@/features/sidebar/sidebar-favorites";
import { AccountMenu } from "@/features/sidebar/account-menu";
import { useSidebarCollapsed } from "@/features/sidebar/use-sidebar-collapsed";
import { SearchField } from "@/components/arc/search-field/search-field";
import { Button } from "@/components/arc/button/button";
import { Tooltip } from "@/components/arc/tooltip/tooltip";
import { cn } from "@/lib/utils";
import darkIcon from "@/../assets/mnemosyne-dark.svg";
import lightIcon from "@/../assets/mnemosyne-light.svg";

const navigation = [
  { to: "/", label: "Übersicht", icon: Home, end: true },
  { to: "/decks", label: "Decks", icon: Layers3 },
];

export function Sidebar() {
  const { theme } = useTheme();
  const { t } = useI18n();
  const navigate = useNavigate();
  const { collapsed, toggle } = useSidebarCollapsed();
  const [query, setQuery] = useState("");
  const { data } = useData(
    async () => ({ decks: await api.listDecks(), dashboard: await api.dashboard() }),
    { decks: [], dashboard: null } as { decks: Deck[]; dashboard: Dashboard | null },
  );

  return (
    <>
      {/* Hidden rather than unmounted, so a deck dialog opened from here survives expanding the sidebar. */}
      <div className={cn("fixed top-4 left-4 z-30 flex gap-1", !collapsed && "hidden")}>
        <SidebarToggle collapsed onToggle={toggle} />
        <CreateMenu compact visible={collapsed} />
      </div>
      {/* The aside animates its width while the content keeps its own, so nothing reflows mid-slide. */}
      <aside
        inert={collapsed}
        aria-hidden={collapsed || undefined}
        className={cn(
          "sticky top-0 h-screen shrink-0 overflow-hidden bg-background transition-[width,border-color] duration-(--duration-standard) ease-(--ease-standard)",
          collapsed
            ? "w-0 border-r border-border border-transparent"
            : "w-[248px] border-r border-border",
        )}
      >
        <div className="flex h-full w-[248px] flex-col gap-6 overflow-y-auto px-4 py-5">
          <div className="flex items-center justify-between gap-2">
            <NavLink to="/" className="flex items-center gap-2.5 px-2 py-1 text-base font-semibold">
              <img
                src={theme === "dark" ? darkIcon : lightIcon}
                alt=""
                className="size-7 rounded-control"
              />
              Mnemosyne
            </NavLink>
            <SidebarToggle collapsed={false} onToggle={toggle} />
          </div>
          <form
            role="search"
            className="[&_label]:sr-only"
            onSubmit={(event) => {
              event.preventDefault();
              navigate(`/decks?q=${encodeURIComponent(query.trim())}`);
            }}
          >
            <SearchField
              clearLabel={t("Suche leeren")}
              label={t("Decks durchsuchen")}
              value={query}
              onValueChange={setQuery}
              placeholder={t("Decks suchen")}
            />
          </form>
          <nav aria-label={t("Hauptnavigation")} className="flex flex-col gap-0.5">
            {navigation.map(({ to, label, icon: Icon, end }) => (
              <NavItem
                key={to}
                to={to}
                end={end}
                label={t(label)}
                icon={<Icon size={20} strokeWidth={1.5} aria-hidden="true" className="shrink-0" />}
              />
            ))}
            <CreateMenu visible={!collapsed} />
          </nav>
          <SidebarFavorites decks={data.decks} />
          <AccountMenu streak={data.dashboard?.streak ?? 0} />
        </div>
      </aside>
    </>
  );
}

function SidebarToggle({ collapsed, onToggle }: { collapsed: boolean; onToggle: () => void }) {
  const { t } = useI18n();
  const label = t(collapsed ? "Seitenleiste ausklappen" : "Seitenleiste einklappen");
  const Icon = collapsed ? PanelLeftOpen : PanelLeftClose;
  return (
    <Tooltip content={`${label} (⌘B)`} side={collapsed ? "right" : "bottom"}>
      <Button
        variant="ghost"
        size="sm"
        aria-label={label}
        aria-expanded={!collapsed}
        onClick={onToggle}
      >
        <Icon size={18} strokeWidth={1.5} aria-hidden="true" />
      </Button>
    </Tooltip>
  );
}
