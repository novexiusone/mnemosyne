import { useEffect, useRef, useState, type KeyboardEvent, type MouseEvent } from "react";

/** Long enough for the pointer to cross the gap between the trigger and the panel. */
const CLOSE_DELAY_MS = 150;

type PointerLike = { pointerType: string };
type AutoFocusEvent = { preventDefault: () => void };

/** Open state for a popover menu that opens on mouse hover as well as on click and keyboard. */
export function useHoverMenu({ enabled }: { enabled: boolean }) {
  const [open, setOpen] = useState(false);
  // True while the menu is open only because the mouse rests on it. Such a menu closes on leave and never takes focus.
  const openedByHover = useRef(false);
  const skipFocusReturn = useRef(false);
  const closeTimer = useRef<number | undefined>(undefined);
  const contentRef = useRef<HTMLDivElement>(null);

  if (!enabled && open) setOpen(false);

  useEffect(() => () => window.clearTimeout(closeTimer.current), []);

  function cancelClose() {
    window.clearTimeout(closeTimer.current);
  }

  function scheduleClose(event: PointerLike) {
    if (event.pointerType !== "mouse" || !openedByHover.current) return;
    cancelClose();
    closeTimer.current = window.setTimeout(() => setOpen(false), CLOSE_DELAY_MS);
  }

  /** Turns a hover-opened menu into a regular one, which stays open until it is dismissed. */
  function pin() {
    cancelClose();
    openedByHover.current = false;
  }

  function focusFirstItem() {
    contentRef.current?.querySelector<HTMLElement>('[role="menuitem"]')?.focus();
  }

  return {
    open,
    onOpenChange(next: boolean) {
      cancelClose();
      setOpen(next);
    },
    /** Closes after a choice whose next focus target is not the trigger, such as a dialog. */
    closeWithoutFocusReturn() {
      cancelClose();
      skipFocusReturn.current = true;
      setOpen(false);
    },
    triggerProps: {
      onPointerEnter(event: PointerLike) {
        if (event.pointerType !== "mouse") return;
        cancelClose();
        if (open) return;
        openedByHover.current = true;
        setOpen(true);
      },
      onPointerLeave: scheduleClose,
      onClick(event: MouseEvent) {
        const wasHovering = open && openedByHover.current;
        pin();
        if (!wasHovering) return;
        // Radix skips its toggle on a prevented click, so the click that follows a hover keeps the menu open.
        event.preventDefault();
        // Enter and Space arrive as clicks with detail 0, and those users need focus inside the menu.
        if (event.detail === 0) focusFirstItem();
      },
      onKeyDown(event: KeyboardEvent) {
        if (event.key !== "ArrowDown") return;
        event.preventDefault();
        pin();
        if (open) focusFirstItem();
        else setOpen(true);
      },
    },
    contentProps: {
      ref: contentRef,
      onPointerEnter: cancelClose,
      onPointerLeave: scheduleClose,
      onOpenAutoFocus(event: AutoFocusEvent) {
        if (openedByHover.current) event.preventDefault();
      },
      onCloseAutoFocus(event: AutoFocusEvent) {
        if (openedByHover.current || skipFocusReturn.current) event.preventDefault();
        openedByHover.current = false;
        skipFocusReturn.current = false;
      },
    },
  };
}
