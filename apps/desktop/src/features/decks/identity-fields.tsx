import type { ReactNode } from "react";
import { EntityIcon } from "@/features/decks/entity-icon";
import { IconPickerPopover } from "@/features/decks/icon-picker-popover";
import { useI18n } from "@/features/settings/i18n";
import { Input } from "@/components/arc/input/input";

/** The head of the deck and folder dialogs: a large icon that opens the picker, next to the name. */
export function IdentityFields({
  kind,
  icon,
  onIconChange,
  name,
  onNameChange,
  nameLabel,
  namePlaceholder,
}: {
  kind: "deck" | "folder";
  icon: string;
  onIconChange: (icon: string) => void;
  name: string;
  onNameChange: (name: string) => void;
  nameLabel: string;
  namePlaceholder: string;
}): ReactNode {
  const { t } = useI18n();
  return (
    <div className="flex items-end gap-3">
      <IconPickerPopover
        value={icon}
        onChange={onIconChange}
        kind={kind}
        trigger={
          <button
            type="button"
            title={t("Emoji oder Icon auswählen")}
            aria-label={t("Emoji oder Icon auswählen")}
            className="flex size-9 flex-none items-center justify-center rounded-control bg-surface-muted text-foreground transition-colors duration-(--duration-fast) hover:bg-surface-hover"
          >
            <EntityIcon icon={icon} kind={kind} />
          </button>
        }
      />
      <div className="min-w-0 flex-1">
        <Input
          label={nameLabel}
          placeholder={namePlaceholder}
          value={name}
          onChange={(event) => onNameChange(event.target.value)}
          required
          autoFocus
        />
      </div>
    </div>
  );
}
