import type { ReactNode } from "react";
import * as TabsPrimitive from "@radix-ui/react-tabs";
import { useI18n } from "@/features/settings/i18n";
import { settingsTabs, type SettingsTab } from "@/features/settings/settings-tab-list";

/** Vertical navigation next to the settings content; Arc's tabs only lay out horizontally. */
export function SettingsTabs({
  value,
  onValueChange,
  children,
}: {
  value: SettingsTab;
  onValueChange: (value: string) => void;
  children: ReactNode;
}) {
  const { t } = useI18n();
  return (
    <TabsPrimitive.Root
      value={value}
      onValueChange={onValueChange}
      orientation="vertical"
      className="flex items-start gap-8"
    >
      <TabsPrimitive.List
        aria-label={t("Einstellungsbereiche")}
        className="sticky top-0 flex w-[200px] flex-none flex-col gap-0.5"
      >
        {settingsTabs.map((tab) => (
          <TabsPrimitive.Trigger
            key={tab.value}
            value={tab.value}
            className="flex h-9 w-full items-center gap-2.5 rounded-control px-2.5 text-left text-[13px] text-muted transition-colors hover:bg-surface-hover hover:text-foreground data-[state=active]:bg-surface-hover data-[state=active]:font-medium data-[state=active]:text-foreground"
          >
            <tab.icon size={16} strokeWidth={1.5} aria-hidden="true" className="flex-none" />
            <span className="truncate">{t(tab.label)}</span>
          </TabsPrimitive.Trigger>
        ))}
      </TabsPrimitive.List>
      <div className="flex min-w-0 flex-1 flex-col gap-6">{children}</div>
    </TabsPrimitive.Root>
  );
}

export function SettingsPanel({ value, children }: { value: SettingsTab; children: ReactNode }) {
  return (
    <TabsPrimitive.Content
      value={value}
      className="flex flex-col gap-6 text-foreground outline-none"
    >
      {children}
    </TabsPrimitive.Content>
  );
}
