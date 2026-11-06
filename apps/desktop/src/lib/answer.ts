export function evaluateTypein(
  expected: string,
  actual: string,
  caseSensitive: boolean,
  ignoreWhitespace: boolean,
): boolean {
  const normalize = (value: string) => {
    let normalized = value.normalize("NFKC");
    if (ignoreWhitespace) normalized = normalized.trim().replace(/\s+/g, " ");
    if (!caseSensitive) normalized = normalized.toLocaleLowerCase();
    return normalized;
  };
  const answer = normalize(actual);
  return expected.split("|").some((alternative) => normalize(alternative) === answer);
}
