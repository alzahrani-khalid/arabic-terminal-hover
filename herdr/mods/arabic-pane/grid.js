// The view reports complete rows of logical cells, including wide graphemes.
// Only the local phrase is sent to the overlay. Keep digits in logical order.
const script = /(?=\p{Letter})\p{Script=Arabic}/u;
const phrases = /[؟!؛٪]?[\p{Script=Arabic}\u064B-\u065F\u0670\u06D6-\u06ED\d]+(?:[ \t\u00A0\u200C\u200D،٫٬:./%٪–—·-]*[\p{Script=Arabic}\u064B-\u065F\u0670\u06D6-\u06ED\d]+)*[؟!؛٪]?/gu;

export function phraseAt(cells, fraction) {
  if (!cells?.length || !(fraction >= 0 && fraction < 1)) return null;
  const columns = cells.reduce((sum, cell) => sum + (cell.wide ? 2 : 1), 0);
  const col = Math.floor(fraction * columns);
  let row = "", column = 0, offset = -1;
  for (const cell of cells) {
    const end = column + (cell.wide ? 2 : 1);
    if (column <= col && col < end) offset = row.length;
    column = end;
    row += cell.text || " ";
  }
  for (const match of row.matchAll(phrases)) {
    if (match.index > offset) break;
    if (offset < match.index + match[0].length && script.test(match[0])) return match[0];
  }
  return null;
}

// The header's actual bounds include Herdr's zoom. For vertical splits, use
// the next header in this column as the lower boundary of the current pane.
export function locate(point, head, others, bottom, rows, style) {
  if (!head || !(rows > 0)) return null;
  const scale = head.height / style.header;
  const x = point.x - head.x - style.padX * scale;
  const width = head.width - 2 * style.padX * scale;
  if (!(scale > 0 && x >= 0 && x < width)) return null;

  const top = head.y + head.height + style.padY * scale;
  let end = bottom - (style.inset + style.border) * scale;
  for (const other of others) {
    if (other.y <= head.y + head.height || point.x < other.x || point.x >= other.x + other.width) continue;
    end = Math.min(end, other.y - (style.gap + 2 * style.border) * scale);
  }
  const height = end - style.padY * scale - top;
  const nominal = style.font * 1.32 * style.line * scale;
  const measured = height / rows;
  const pitch = measured > nominal * 0.7 && measured < nominal * 1.28 ? measured : nominal;
  const row = Math.floor((point.y - top) / pitch);
  if (!(row >= 0 && row < rows) || point.y >= end) return null;
  return { row, fraction: x / width, scale };
}

export function previewAt(read, pane, point, header, others, bottom, style) {
  if (!pane?.terminal || !header) return null;
  // Alternate screens have no scrollback. Their total is the viewport height.
  const offset = pane.scroll?.offset ?? 0;
  const rows = pane.scroll?.len ?? read(pane.terminal, 0, 1)?.total;
  const hit = locate(point, header, others, bottom, rows, style);
  if (!hit) return null;
  const row = offset + hit.row;
  const cells = read(pane.terminal, row, 1)?.rows?.[0]?.cells;
  const phrase = phraseAt(cells, hit.fraction);
  return phrase ? { phrase, row, scale: hit.scale } : null;
}
