export function renderCloze(content: string, activeIndex: number, revealed: boolean): string {
  if (!activeIndex) return content;
  return content.replace(
    /\{\{c(\d+)::(.*?)(?:::(.*?))?\}\}/g,
    (_match, index: string, answer: string, hint?: string) => {
      if (Number(index) !== activeIndex) return answer;
      if (revealed) return `**${answer}**`;
      return `**[${hint || "…"}]**`;
    },
  );
}

export function clozeCount(content: string): number {
  return new Set(Array.from(content.matchAll(/\{\{c(\d+)::/g), (match) => Number(match[1]))).size;
}
