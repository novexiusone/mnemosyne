import { useRef, useState, type DragEvent } from "react";

function carriesFiles(event: DragEvent) {
  return event.dataTransfer.types.includes("Files");
}

/** Drag handlers for a drop target. Dragged text is left to the browser and the editor. */
export function useMediaDrop(onFiles: (files: File[], event: DragEvent) => void) {
  // Enter and leave also fire for every child, so only the count says when the pointer left.
  const entered = useRef(0);
  const [dropping, setDropping] = useState(false);

  function onDrop(event: DragEvent) {
    entered.current = 0;
    setDropping(false);
    if (!carriesFiles(event)) return;
    event.preventDefault();
    event.stopPropagation();
    onFiles(Array.from(event.dataTransfer.files), event);
  }

  const dragHandlers = {
    onDragEnter(event: DragEvent) {
      if (!carriesFiles(event)) return;
      entered.current += 1;
      setDropping(true);
    },
    onDragOver(event: DragEvent) {
      if (!carriesFiles(event)) return;
      event.preventDefault();
      event.dataTransfer.dropEffect = "copy";
    },
    onDragLeave(event: DragEvent) {
      if (!carriesFiles(event)) return;
      entered.current = Math.max(0, entered.current - 1);
      if (entered.current === 0) setDropping(false);
    },
  };

  return { dropping, dragHandlers, onDrop };
}
