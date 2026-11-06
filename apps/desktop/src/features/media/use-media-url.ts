import { useEffect, useState } from "react";
import { convertFileSrc } from "@tauri-apps/api/core";
import { api } from "@/lib/tauri";

export function useMediaUrl(filename: string) {
  const [directory, setDirectory] = useState("");
  useEffect(() => {
    void api
      .mediaDir()
      .then(setDirectory)
      .catch(() => undefined);
  }, []);
  if (!filename || /^(https?:|data:|asset:|blob:|\/)/.test(filename)) return filename;
  return directory ? convertFileSrc(`${directory}/${filename}`) : "";
}
