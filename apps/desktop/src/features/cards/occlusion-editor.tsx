import { useState } from "react";
import type { Occlusion } from "@/lib/types";
import { useMediaUrl } from "@/features/media/use-media-url";
import { MediaPicker } from "@/features/media/media-picker";
import { Button } from "@/components/arc/button/button";
import { useI18n } from "@/features/settings/i18n";

export function OcclusionEditor({
  front,
  occlusions,
  onFrontChange,
  onChange,
}: {
  front: string;
  occlusions: Occlusion[];
  onFrontChange: (front: string) => void;
  onChange: (occlusions: Occlusion[]) => void;
}) {
  const { t } = useI18n();
  const filename = front.match(/\]\(([^)]+)\)/)?.[1] ?? "";
  const imageUrl = useMediaUrl(filename);
  const [draft, setDraft] = useState<Occlusion | null>(null);

  function position(event: React.PointerEvent<HTMLDivElement>) {
    const rect = event.currentTarget.getBoundingClientRect();
    return {
      x: Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width)),
      y: Math.min(1, Math.max(0, (event.clientY - rect.top) / rect.height)),
    };
  }

  return (
    <div className="flex flex-col gap-3">
      <MediaPicker onInsert={(filename) => onFrontChange(`![](${filename})`)} />
      {imageUrl && (
        <div
          className="relative inline-block max-w-full select-none overflow-hidden rounded-control border"
          onPointerDown={(event) => {
            if (event.button !== 0) return;
            const point = position(event);
            event.currentTarget.setPointerCapture(event.pointerId);
            setDraft({ id: crypto.randomUUID(), x: point.x, y: point.y, width: 0, height: 0 });
          }}
          onPointerMove={(event) => {
            if (!draft) return;
            const point = position(event);
            setDraft((current) =>
              current
                ? {
                    ...current,
                    width: Math.abs(point.x - current.x),
                    height: Math.abs(point.y - current.y),
                    x: Math.min(point.x, current.x),
                    y: Math.min(point.y, current.y),
                  }
                : current,
            );
          }}
          onPointerUp={() => {
            if (draft && draft.width > 0.01 && draft.height > 0.01)
              onChange([...occlusions, draft]);
            setDraft(null);
          }}
        >
          <img src={imageUrl} alt="" className="block max-w-full" draggable={false} />
          {occlusions.map((occlusion, index) => (
            <div
              key={occlusion.id}
              className="absolute border-2 border-info bg-info/20"
              style={rectStyle(occlusion)}
            >
              <Button
                type="button"
                variant="danger"
                size="sm"
                className="absolute -right-2 -top-2 size-6 p-0"
                aria-label={t("Maske entfernen")}
                onClick={() => onChange(occlusions.filter((_, item) => item !== index))}
              >
                ×
              </Button>
            </div>
          ))}
          {draft && (
            <div className="absolute border-2 border-info bg-info/20" style={rectStyle(draft)} />
          )}
        </div>
      )}
      <p className="text-xs text-muted-foreground">
        {t(
          "Ziehe einen Rahmen über den zu verdeckenden Bereich. Jede Maske wird eine eigene Lernkarte.",
        )}
      </p>
    </div>
  );
}

function rectStyle(occlusion: Occlusion): React.CSSProperties {
  return {
    left: `${occlusion.x * 100}%`,
    top: `${occlusion.y * 100}%`,
    width: `${occlusion.width * 100}%`,
    height: `${occlusion.height * 100}%`,
  };
}
