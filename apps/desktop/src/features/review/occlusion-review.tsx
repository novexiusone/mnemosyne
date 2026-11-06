import type { Occlusion } from "@/lib/types";
import { useMediaUrl } from "@/features/media/use-media-url";

export function OcclusionReview({
  front,
  occlusions,
  activeIndex,
  revealed,
}: {
  front: string;
  occlusions: Occlusion[];
  activeIndex: number;
  revealed: boolean;
}) {
  const filename = front.match(/\]\(([^)]+)\)/)?.[1] ?? "";
  const imageUrl = useMediaUrl(filename);
  return (
    <div className="relative inline-block max-w-full overflow-hidden rounded-control">
      {imageUrl && <img src={imageUrl} alt="" className="block max-w-full" />}
      {occlusions.map((occlusion, index) => {
        const active = index + 1 === activeIndex;
        return (
          <div
            key={occlusion.id}
            className={
              active && revealed ? "absolute border-4 border-success" : "absolute bg-black"
            }
            style={{
              left: `${occlusion.x * 100}%`,
              top: `${occlusion.y * 100}%`,
              width: `${occlusion.width * 100}%`,
              height: `${occlusion.height * 100}%`,
            }}
          />
        );
      })}
    </div>
  );
}
