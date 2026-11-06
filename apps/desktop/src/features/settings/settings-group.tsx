import type { ReactNode } from "react";

export function SettingsGroup({
  title,
  description,
  children,
}: {
  title: string;
  description?: string;
  children: ReactNode;
}) {
  return (
    <section className="flex flex-col gap-2">
      <div className="flex flex-col gap-0.5 px-1">
        <h2 className="text-[13px] font-medium">{title}</h2>
        {description && <p className="text-xs text-muted">{description}</p>}
      </div>
      <div className="flex flex-col gap-5 rounded-panel border bg-background p-5">{children}</div>
    </section>
  );
}
