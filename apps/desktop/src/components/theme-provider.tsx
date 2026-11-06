import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { flushSync } from "react-dom";

type Theme = "light" | "dark";
const ThemeContext = createContext<{ theme: Theme; setTheme: (theme: Theme) => void }>({
  theme: "light",
  setTheme: () => undefined,
});

export function ThemeProvider({ children }: { children: ReactNode }) {
  const [theme, setTheme] = useState<Theme>(() =>
    localStorage.getItem("mnemosyne-theme") === "dark" ? "dark" : "light",
  );
  useEffect(() => {
    document.documentElement.dataset.theme = theme;
    localStorage.setItem("mnemosyne-theme", theme);
  }, [theme]);
  useEffect(() => {
    const followOtherWindow = (event: StorageEvent) => {
      if (event.key === "mnemosyne-theme") setTheme(event.newValue === "dark" ? "dark" : "light");
    };
    window.addEventListener("storage", followOtherWindow);
    return () => window.removeEventListener("storage", followOtherWindow);
  }, []);
  function changeTheme(next: Theme) {
    if (!document.startViewTransition) return setTheme(next);
    document.startViewTransition(() => flushSync(() => setTheme(next)));
  }
  return (
    <ThemeContext.Provider value={{ theme, setTheme: changeTheme }}>
      {children}
    </ThemeContext.Provider>
  );
}

export function useTheme() {
  return useContext(ThemeContext);
}
