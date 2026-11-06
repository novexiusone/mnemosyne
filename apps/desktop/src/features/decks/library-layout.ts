/** Name, new, learning, due and the row actions; the header and every row share these columns. */
export const LIBRARY_COLUMNS = "grid grid-cols-[minmax(0,1fr)_56px_56px_56px_68px] items-center";

const INDENT_PX = 20;

export const rowIndent = (depth: number) => (depth - 1) * INDENT_PX;
