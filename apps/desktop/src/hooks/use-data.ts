import { useCallback, useEffect, useRef, useState } from "react";
import { errorMessage } from "@/lib/tauri";

export function useData<T>(loader: () => Promise<T>, initial: T, dependencies: unknown[] = []) {
  const [data, setData] = useState<T>(initial);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const loaderRef = useRef(loader);
  const dependencyKey = JSON.stringify(dependencies);

  useEffect(() => {
    loaderRef.current = loader;
  }, [loader]);

  const reload = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      setData(await loaderRef.current());
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void Promise.resolve().then(reload);
    window.addEventListener("mnemosyne:data-changed", reload);
    return () => window.removeEventListener("mnemosyne:data-changed", reload);
  }, [reload, dependencyKey]);

  return { data, loading, error, reload, setData };
}
