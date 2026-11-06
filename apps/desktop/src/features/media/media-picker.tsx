import { useState } from "react";
import { ImagePlus } from "lucide-react";
import { errorMessage } from "@/lib/tauri";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";
import { Alert } from "@/components/arc/alert/alert";
import { pickMedia } from "./pick-media";

export function MediaPicker({ onInsert }: { onInsert: (filename: string) => void }) {
  const [error, setError] = useState("");
  const { t } = useI18n();
  async function choose() {
    try {
      const media = await pickMedia("images");
      if (media) onInsert(media.filename);
      setError("");
    } catch (reason) {
      setError(errorMessage(reason));
    }
  }
  return (
    <div className="flex items-center gap-2">
      <Button type="button" variant="secondary" size="sm" onClick={() => void choose()}>
        <ImagePlus size={16} />
        {t("Bild auswählen")}
      </Button>
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
    </div>
  );
}
