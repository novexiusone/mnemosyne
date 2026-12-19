import { useId } from "react";
import type { McpPermission } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { Checkbox } from "@/components/arc/checkbox/checkbox";

const ACTIONS = [
  { action: "read", label: "Lesen" },
  { action: "create", label: "Erstellen" },
  { action: "update", label: "Bearbeiten" },
  { action: "delete", label: "Löschen" },
] as const;

const AREAS = [
  { area: "decks", label: "Decks", actions: ACTIONS },
  { area: "folders", label: "Deckordner", actions: ACTIONS },
  { area: "cards", label: "Karteikarten", actions: ACTIONS },
  { area: "statistics", label: "Statistik", actions: ACTIONS.slice(0, 1) },
] as const;

export function McpPermissions({
  permissions,
  disabled,
  onChange,
}: {
  permissions: McpPermission[];
  disabled: boolean;
  onChange: (permissions: McpPermission[]) => void;
}) {
  const { t } = useI18n();
  const id = useId();

  function toggle(permission: McpPermission, allowed: boolean) {
    const others = permissions.filter((other) => other !== permission);
    onChange(allowed ? [...others, permission] : others);
  }

  return (
    <fieldset className="flex flex-col gap-2">
      <legend className="text-[13px] font-medium">{t("Erlaubte Funktionen")}</legend>
      <p className="text-xs text-muted">
        {t(
          "Was nicht angekreuzt ist, bietet der Server gar nicht an. Gelöschte Decks nehmen ihre Karten mit.",
        )}
      </p>
      {AREAS.map(({ area, label, actions }) => (
        <div
          key={area}
          role="group"
          aria-labelledby={`${id}-${area}`}
          className="grid grid-cols-[7rem_repeat(4,minmax(0,1fr))] items-center gap-2"
        >
          <span id={`${id}-${area}`} className="text-[13px]">
            {t(label)}
          </span>
          {actions.map(({ action, label: actionLabel }) => {
            const permission = `${action}_${area}` as McpPermission;
            return (
              <Checkbox
                key={action}
                label={t(actionLabel)}
                checked={permissions.includes(permission)}
                disabled={disabled}
                onCheckedChange={(checked) => toggle(permission, checked === true)}
              />
            );
          })}
        </div>
      ))}
    </fieldset>
  );
}
