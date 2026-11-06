import { open } from "@tauri-apps/plugin-dialog";
import { api } from "@/lib/tauri";
import type { ImportedMedia } from "@/lib/types";

const FILE_TYPES = {
  images: ["png", "jpg", "jpeg", "gif", "webp", "svg"],
  all: [
    "png",
    "jpg",
    "jpeg",
    "gif",
    "webp",
    "svg",
    "mp3",
    "wav",
    "ogg",
    "m4a",
    "mp4",
    "webm",
    "mov",
  ],
};
const PASTED_EXTENSIONS: Record<string, string> = {
  "image/png": "png",
  "image/jpeg": "jpg",
  "image/gif": "gif",
  "image/webp": "webp",
};

/** What each file imported in this session saved, shown while its image is selected. */
const savings = new Map<string, { original: number; stored: number }>();

function remember(media: ImportedMedia) {
  savings.set(media.filename, { original: media.original_bytes, stored: media.stored_bytes });
  return media;
}

export function savingsOf(filename: string) {
  return savings.get(filename);
}

export async function pickMedia(kind: keyof typeof FILE_TYPES): Promise<ImportedMedia | null> {
  const path = await open({
    multiple: false,
    filters: [{ name: "Media", extensions: FILE_TYPES[kind] }],
  });
  return path ? remember(await api.importMedia(path)) : null;
}

export function isPastableImage(file: File) {
  return file.type in PASTED_EXTENSIONS;
}

export async function importPastedImage(file: File): Promise<ImportedMedia> {
  const bytes = Array.from(new Uint8Array(await file.arrayBuffer()));
  return remember(await api.importMediaBytes(bytes, PASTED_EXTENSIONS[file.type]));
}
