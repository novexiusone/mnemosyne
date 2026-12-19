import { useState } from "react";
import { useI18n } from "@/features/settings/i18n";
import { Input } from "@/components/arc/input/input";

const MIN_PORT = 1024;
const MAX_PORT = 65535;

/** Applies on Enter or blur, not per keystroke, because every change restarts the server. */
export function McpPortField({
  port,
  disabled,
  onCommit,
}: {
  port: number;
  disabled: boolean;
  onCommit: (port: number) => Promise<void>;
}) {
  const { t } = useI18n();
  const [draft, setDraft] = useState<string | null>(null);
  const [invalid, setInvalid] = useState(false);

  async function commit() {
    if (draft === null) return;
    const next = Number(draft);
    if (next < MIN_PORT || next > MAX_PORT) {
      setInvalid(true);
      return;
    }
    if (next !== port) await onCommit(next);
    setDraft(null);
  }

  return (
    <div className="w-52">
      <Input
        label={t("Port")}
        inputMode="numeric"
        maxLength={5}
        value={draft ?? String(port)}
        disabled={disabled}
        error={invalid ? t("Erlaubt sind 1024 bis 65535.") : undefined}
        onChange={(event) => {
          setDraft(event.target.value.replace(/\D/g, ""));
          setInvalid(false);
        }}
        onBlur={() => void commit()}
        onKeyDown={(event) => {
          if (event.key === "Enter") event.currentTarget.blur();
        }}
      />
    </div>
  );
}
