import { Eye, Pencil } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";

export type CardView = "edit" | "preview";

export function ViewToggle({
  value,
  onChange,
}: {
  value: CardView;
  onChange: (view: CardView) => void;
}) {
  const { t } = useI18n();
  const options = [
    { view: "edit", label: t("Bearbeiten"), icon: Pencil },
    { view: "preview", label: t("Vorschau"), icon: Eye },
  ] as const;
  return (
    <div role="radiogroup" aria-label={t("Ansicht")} className="flex flex-none gap-0.5">
      {options.map(({ view, label, icon: Icon }) => (
        <button
          key={view}
          type="button"
          role="radio"
          aria-checked={value === view}
          aria-label={label}
          title={label}
          onClick={() => onChange(view)}
          className={cn(
            "flex h-8 w-[34px] items-center justify-center rounded-tab transition-colors",
            value === view
              ? "bg-surface-hover text-foreground"
              : "text-muted hover:text-foreground",
          )}
        >
          <Icon size={16} strokeWidth={1.75} aria-hidden="true" />
        </button>
      ))}
    </div>
  );
}
