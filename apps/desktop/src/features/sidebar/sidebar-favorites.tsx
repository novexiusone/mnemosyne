import { useNavigate } from "react-router-dom";
import { Plus } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { NavItem } from "@/features/sidebar/nav-item";
import { EntityIcon } from "@/features/decks/entity-icon";
import { Button } from "@/components/arc/button/button";
import { Tooltip } from "@/components/arc/tooltip/tooltip";
import type { Deck } from "@/lib/types";

export function SidebarFavorites({ decks }: { decks: Deck[] }) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const favorites = decks.filter((deck) => deck.favorite);
  return (
    <section aria-labelledby="favorites-heading" className="flex flex-col gap-1.5">
      <div className="flex items-center justify-between pl-3">
        <h2 id="favorites-heading" className="text-xs font-medium text-muted">
          {t("Favoriten")}
        </h2>
        <Tooltip content={t("Decks verwalten")}>
          <Button
            variant="ghost"
            size="sm"
            aria-label={t("Decks verwalten")}
            onClick={() => navigate("/decks")}
          >
            <Plus size={16} strokeWidth={1.5} aria-hidden="true" />
          </Button>
        </Tooltip>
      </div>
      {favorites.map((deck) => (
        <NavItem
          key={deck.id}
          to={`/decks/${deck.id}`}
          label={deck.name}
          className="h-9 font-normal [&>span:first-of-type]:text-foreground"
          icon={<EntityIcon icon={deck.icon || "lucide:Star"} className="text-warning" />}
          trailing={
            <span className="text-xs tabular-nums text-muted">
              {deck.new_count + deck.learning_count + deck.due_count}
            </span>
          }
        />
      ))}
      {!favorites.length && (
        <p className="px-3 text-xs text-muted">{t("Markiere Decks mit dem Stern.")}</p>
      )}
    </section>
  );
}
