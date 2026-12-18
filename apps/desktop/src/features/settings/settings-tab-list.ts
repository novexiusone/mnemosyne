import {
  ArrowLeftRight,
  Bell,
  GraduationCap,
  Plug,
  SlidersHorizontal,
  Sparkles,
  UserRound,
  type LucideIcon,
} from "lucide-react";

export const settingsTabs = [
  { value: "general", label: "Allgemein", icon: SlidersHorizontal },
  { value: "learning", label: "Lernen", icon: GraduationCap },
  { value: "notifications", label: "Erinnerungen", icon: Bell },
  { value: "account", label: "Konto", icon: UserRound },
  { value: "ai", label: "KI", icon: Sparkles },
  { value: "mcp", label: "MCP", icon: Plug },
  { value: "import-export", label: "Import & Export", icon: ArrowLeftRight },
] as const satisfies readonly { value: string; label: string; icon: LucideIcon }[];

export type SettingsTab = (typeof settingsTabs)[number]["value"];

export function isSettingsTab(value: string): value is SettingsTab {
  return settingsTabs.some((tab) => tab.value === value);
}
