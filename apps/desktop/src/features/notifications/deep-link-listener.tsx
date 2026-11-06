import { useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { getCurrent, onOpenUrl } from "@tauri-apps/plugin-deep-link";

export function DeepLinkListener() {
  const navigate = useNavigate();
  useEffect(() => {
    let unlisten: (() => void) | undefined;
    const openReview = (urls: string[] | null) => {
      if (urls?.includes("mnemosyne://review")) navigate("/review");
    };
    void getCurrent().then(openReview);
    void onOpenUrl(openReview).then((cleanup) => {
      unlisten = cleanup;
    });
    return () => unlisten?.();
  }, [navigate]);
  return null;
}
