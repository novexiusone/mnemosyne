import { useCallback, useEffect, useState } from "react";

const STORAGE_KEY = "mnemosyne-collapsed-folders";

function readCollapsed(): string[] {
  try {
    const stored: unknown = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? "[]");
    return Array.isArray(stored) ? stored.filter((id) => typeof id === "string") : [];
  } catch {
    return [];
  }
}

/** Remembers closed folders rather than open ones, so a freshly created folder starts open. */
export function useCollapsedFolders() {
  const [collapsed, setCollapsed] = useState(() => new Set(readCollapsed()));

  useEffect(() => {
    localStorage.setItem(STORAGE_KEY, JSON.stringify([...collapsed]));
  }, [collapsed]);

  const setOpen = useCallback((id: string, open: boolean) => {
    setCollapsed((current) => {
      if (current.has(id) !== open) return current;
      const next = new Set(current);
      if (open) next.delete(id);
      else next.add(id);
      return next;
    });
  }, []);

  return { isOpen: (id: string) => !collapsed.has(id), setOpen };
}
