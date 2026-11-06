import type { ReactNode } from "react";
import { NavLink } from "react-router-dom";
import { cn } from "@/lib/utils";

export const navItemClass =
  "flex h-9 shrink-0 items-center gap-3 rounded-control px-3 text-[13px] font-medium text-muted transition-colors duration-(--duration-fast) hover:bg-surface-hover hover:text-foreground";
export const navItemActiveClass = "bg-surface-hover text-foreground";

export function NavItem({
  to,
  end,
  icon,
  label,
  trailing,
  className,
}: {
  to: string;
  end?: boolean;
  icon: ReactNode;
  label: string;
  trailing?: ReactNode;
  className?: string;
}) {
  return (
    <NavLink
      to={to}
      end={end}
      className={({ isActive }) => cn(navItemClass, isActive && navItemActiveClass, className)}
    >
      {icon}
      <span className="min-w-0 flex-1 truncate">{label}</span>
      {trailing}
    </NavLink>
  );
}
