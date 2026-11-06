import type { CardKind } from "@/lib/types";

export const CARD_KINDS: {
  value: CardKind;
  label: string;
  how: string;
  see: string;
  answer: string;
}[] = [
  {
    value: "basic",
    label: "Vorder-/Rückseite",
    how: "Eine Frage vorne, die Antwort hinten. Der Standard für fast alles.",
    see: "Frage",
    answer: "Antwort aufdecken",
  },
  {
    value: "reversed",
    label: "Beidseitig",
    how: "Du lernst beide Richtungen: Beide Seiten werden einmal als Frage gestellt. Gut für Vokabeln und Fachbegriffe.",
    see: "Seite A",
    answer: "Seite B, und umgekehrt",
  },
  {
    value: "cloze",
    label: "Lückentext",
    how: "Schreibe einen Satz, markiere ein Wort und klicke auf „Lücke“. Eine Rückseite gibt es nicht: Das verdeckte Wort ist die Antwort, und jede Lücke wird eine eigene Karte.",
    see: "Die [ … ] ist für das Routing zuständig.",
    answer: "Vermittlungsschicht",
  },
  {
    value: "typein",
    label: "Antwort tippen",
    how: "Du tippst die Antwort beim Lernen selbst ein. Danach vergleicht die App sie mit der richtigen Antwort. Am besten für kurze, eindeutige Antworten.",
    see: "Frage + Eingabefeld",
    answer: "Vergleich mit der richtigen Antwort",
  },
  {
    value: "image_occlusion",
    label: "Bildlücke",
    how: "Wähle ein Bild und ziehe Rechtecke über die Stellen, die du lernen willst. Vorder- und Rückseite gibt es nicht: Das Bild ist die Karte, und jeder Bereich wird eine eigene Karte.",
    see: "Bild mit verdecktem Bereich",
    answer: "Bereich aufdecken",
  },
];

/** Which cards a note produces, in the order the preview pages through them. */
export function cardIndices(kind: CardKind, front: string, occlusionCount: number): number[] {
  switch (kind) {
    case "reversed":
      return [0, -1];
    case "cloze":
      return [...new Set(Array.from(front.matchAll(/\{\{c(\d+)::/g), (m) => Number(m[1])))].sort(
        (a, b) => a - b,
      );
    case "image_occlusion":
      return Array.from({ length: occlusionCount }, (_, index) => index + 1);
    default:
      return [0];
  }
}
