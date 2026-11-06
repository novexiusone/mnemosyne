import { Link, type LinkProps } from "react-router-dom";
import type { ButtonSize, ButtonVariant } from "@/components/arc/button/button";
import styles from "@/components/arc/button/button.module.css";
import { cn } from "@/lib/utils";

/** A router link that looks like an Arc button, for actions that navigate. */
export function ButtonLink({
  variant = "secondary",
  size = "md",
  disabled = false,
  className,
  children,
  ...props
}: LinkProps & { variant?: ButtonVariant; size?: ButtonSize; disabled?: boolean }) {
  return (
    <Link
      {...props}
      aria-disabled={disabled || undefined}
      tabIndex={disabled ? -1 : props.tabIndex}
      onClick={(event) => (disabled ? event.preventDefault() : props.onClick?.(event))}
      className={cn(
        styles.button,
        styles[variant],
        styles[size],
        disabled && "pointer-events-none opacity-50",
        className,
      )}
    >
      <span className={styles.labelPhase}>{children}</span>
    </Link>
  );
}
