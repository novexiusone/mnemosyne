import { useEffect, useState } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import remarkMath from "remark-math";
import rehypeKatex from "rehype-katex";
import rehypeRaw from "rehype-raw";
import rehypeSanitize, { defaultSchema, type Options as SanitizeSchema } from "rehype-sanitize";
import { convertFileSrc } from "@tauri-apps/api/core";
import { AudioPlayer } from "@/features/media/audio-player";
import { api } from "@/lib/tauri";
import { renderCloze } from "@/lib/cloze";
import { cn } from "@/lib/utils";
import "katex/dist/katex.min.css";

/** Cards may hold inline HTML for underline, highlight and text color, and nothing else beyond the defaults. */
const sanitizeSchema: SanitizeSchema = {
  ...defaultSchema,
  tagNames: [...(defaultSchema.tagNames ?? []), "u", "mark", "span"],
  attributes: {
    ...defaultSchema.attributes,
    span: ["dataColor"],
    code: [["className", /^language-./, "math-inline", "math-display"]],
  },
};

function imageWidth(title: unknown) {
  return /^width=(\d+)$/.exec(typeof title === "string" ? title : "")?.[1];
}

export function MarkdownView({
  content,
  className,
  clozeIndex = 0,
  revealed = true,
}: {
  content: string;
  className?: string;
  clozeIndex?: number;
  revealed?: boolean;
}) {
  const [mediaDir, setMediaDir] = useState("");
  useEffect(() => {
    void api
      .mediaDir()
      .then(setMediaDir)
      .catch(() => undefined);
  }, []);
  return (
    <div className={cn("markdown text-sm", className)}>
      <ReactMarkdown
        remarkPlugins={[remarkGfm, remarkMath]}
        rehypePlugins={[rehypeRaw, [rehypeSanitize, sanitizeSchema], rehypeKatex]}
        components={{
          img: ({ src, title, alt }) => {
            const source = typeof src === "string" ? src : "";
            const resolved =
              mediaDir && source && !/^(https?:|data:|asset:|blob:|\/)/.test(source)
                ? convertFileSrc(`${mediaDir}/${source}`)
                : source;
            if (/\.(mp3|wav|ogg|m4a)$/i.test(source)) return <AudioPlayer src={resolved} />;
            if (/\.(mp4|webm|mov)$/i.test(source))
              return <video controls src={resolved} className="max-w-full rounded-control" />;
            const width = imageWidth(title);
            return (
              <img
                src={resolved}
                loading="lazy"
                className={width ? "media-image" : undefined}
                style={width ? { width: `${width}%` } : undefined}
                alt={alt}
              />
            );
          },
        }}
      >
        {renderCloze(content, clozeIndex, revealed)}
      </ReactMarkdown>
    </div>
  );
}
