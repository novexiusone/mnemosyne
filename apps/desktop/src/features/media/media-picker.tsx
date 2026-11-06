import { useState } from "react";
import { ImagePlus } from "lucide-react";
import { errorMessage } from "@/lib/tauri";
import { cn } from "@/lib/utils";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";
import { Alert } from "@/components/arc/alert/alert";
import { importMediaFile, isImportableImage, pickMedia } from "./pick-media";
import { useMediaDrop } from "./use-media-drop";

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
  const { dropping, dragHandlers, onDrop } = useMediaDrop((files) => {
    const image = files.find(isImportableImage);
    if (!image) {
      setError("Hier lassen sich nur Bilder einfügen.");
      return;
    }
    importMediaFile(image)
      .then((media) => {
        onInsert(media.filename);
        setError("");
      })
      .catch((reason) => setError(errorMessage(reason)));
  });
  return (
    <div
      {...dragHandlers}
      onDrop={onDrop}
      className={cn(
        "flex flex-wrap items-center gap-3 rounded-control border border-dashed p-3 transition-colors duration-(--duration-fast)",
        dropping ? "border-border-strong bg-surface-hover" : "border-border",
      )}
    >
      <Button type="button" variant="secondary" size="sm" onClick={() => void choose()}>
        <ImagePlus size={16} />
        {t("Bild auswählen")}
      </Button>
      <span className="text-[13px] text-muted">{t("oder hierher ziehen")}</span>
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
    </div>
  );
}
