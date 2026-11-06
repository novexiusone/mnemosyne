import { Lightbulb } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";

export function HintField({
  value,
  onChange,
  className,
}: {
  value: string;
  onChange: (hint: string) => void;
  className?: string;
}) {
  const { t } = useI18n();
  return (
    <label
      className={cn(
        "flex h-9 flex-none items-center gap-2.5 rounded-control border border-border-strong bg-surface px-3.5",
        className,
      )}
    >
      <Lightbulb size={17} strokeWidth={1.75} className="flex-none text-muted" aria-hidden="true" />
      <input
        aria-label={t("Hinweis")}
        placeholder={t("Hinweis hinzufügen (optional)")}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        className="min-w-0 flex-1 bg-transparent text-[13px] outline-none placeholder:text-muted"
      />
      {value.trim() && (
        <span className="flex-none text-xs text-muted">{t("Beim Lernen als Button")}</span>
      )}
    </label>
  );
}
