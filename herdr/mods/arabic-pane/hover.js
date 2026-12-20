import { div } from "gpui-kit";
import { appHome, readTextFile, panes, focused, terminalRows, openOverlay, closeOverlay, settings, layout, window as appWindow } from "herdr";
import { forDisplay } from "./order.js";
import { previewAt } from "./grid.js";

// Herdr shares a module between the header copies in a window. Measure on
// pointer events so a hidden tab or a resized split cannot supply old bounds.
const headers = new Map();
let edge = null;
const same = (a, b) => a?.x === b?.x && a?.y === b?.y;
const box = e => ({
  x: e.position.x - e.local_position.x, y: e.position.y - e.local_position.y,
  width: e.bounds.width, height: e.bounds.height, point: e.position,
});

export function boundary() {
  return div().id("arabic-bottom").size_full()
    .on_window_mouse_move(e => { edge = box(e); });
}

// Some builds skip event observers on a zero-height block. For a windowed
// layout use Herdr's last window bounds if the bottom marker did not fire.
let measured = null;
async function lowerEdge(point, scale) {
  if (same(edge?.point, point)) return edge.y;
  if (!measured || Date.now() - measured.time > 3000) {
    try {
      const saved = JSON.parse(await readTextFile(appHome() + "/window.json"));
      const height = saved?.state === "windowed" && saved.bounds?.[3];
      measured = { height, time: Date.now() };
    } catch { return Infinity; }
  }
  return measured.height ? (measured.height / (settings().zoom || 1) - 28) * scale : Infinity;
}

function styleFor(frame) {
  const s = settings();
  const pad = s.terminal_padding ?? layout()?.terminal_padding ?? [14, 12];
  return {
    header: frame?.header?.height ?? 30, border: frame?.border?.width ?? 1,
    gap: frame?.gap ?? 8, inset: 8, padX: pad[0] ?? pad.x ?? pad.horizontal ?? (typeof pad === "number" ? pad : 14),
    padY: pad[1] ?? pad.y ?? pad.vertical ?? (typeof pad === "number" ? pad : 12),
    font: s.font_size || 14, line: s.terminal_line_height || 1,
  };
}

function visiblePane(id) {
  const win = appWindow();
  if (!win?.visible || !win.active) return null;
  const focus = focused();
  const pane = panes().find(p => p.pane === id && (!focus?.tab || p.tab === focus.tab));
  if (!pane?.terminal) return null;
  if (pane.focused && focus?.shown) return { ...pane, terminal: focus.shown, scroll: null };
  return pane;
}

const lifetime = 4000;

// A floating window can outlive the header that opened it during a reload.
// Always close from the popup's own context too, using the original deadline.
export function armPopup(info, cx) {
  const remaining = (info.expires || 0) - Date.now();
  if (remaining <= 0) {
    closeOverlay(info.overlay);
    return;
  }
  cx.timer.after(Math.min(remaining, lifetime), () => closeOverlay(info.overlay));
}

function show(phrase, point, bottom, scale) {
  const width = Math.min(510, Math.max(96, 34 + [...phrase].length * 13));
  const height = 26 + 34 * Math.ceil(([...phrase].length * 13) / (width - 32));
  const x = Math.max(6, point.x - scale * width / 2);
  const y = point.y + (height + 24) * scale < bottom
    ? point.y + 22 * scale : Math.max(6, point.y - (height + 22) * scale);
  return openOverlay({
    mod: "arabic-pane", kind: "window", frame: "none",
    props: { phrase, origin: { x: point.x, y: point.y }, expires: Date.now() + lifetime },
    width, height, at: { x, y },
  });
}

export function bubble(info, t) {
  const { overlay, phrase, origin, expires } = info;
  if (!origin || !expires || Date.now() >= expires) return div();
  const dismiss = () => closeOverlay(overlay);
  // Core Text shapes this as one string, in logical order, including numbers.
  return div().id("arabic-preview").size_full()
    .on_window_mouse_move(e => {
      if (e.pressed_button || Math.hypot(e.position.x - origin.x, e.position.y - origin.y) > 3) dismiss();
    })
    .on_mouse_down_out(dismiss)
    .on_mouse_down("left", dismiss)
    .rounded(12).border_1().border_color(t.border)
    .bg(t.surface).px(14).flex().justify_center().items_center().overflow_hidden()
    .child(div().font_family("Geeza Pro").text_size(22).line_height("34px")
      .text_right().text_color(t.foreground).child("\u2067" + phrase + "\u2069"));
}

export class Hover {
  clear() {
    const old = this.overlay;
    this.overlay = null;
    if (old != null) closeOverlay(old);
    this.wait?.cancel();
    this.watch?.cancel();
    this.wait = this.watch = this.point = null;
  }

  close() {
    this.clear();
    headers.delete(this.id);
  }

  move(e, cx, id, frame) {
    this.id = id;
    const head = box(e);
    headers.set(id, head);
    const p = e.position;
    if (e.pressed_button || e.local_position.x < 0 || e.local_position.x >= head.width ||
        e.local_position.y <= head.height || frame?.header?.position === "bottom") {
      this.clear();
      return;
    }
    const alternate = !!e.modifiers?.alt;
    if (this.alternate === alternate && (this.wait || this.overlay) && this.point && Math.hypot(this.point.x - p.x, this.point.y - p.y) <= 3) return;
    this.clear();
    this.alternate = alternate;
    this.point = p;
    this.wait = cx.spawn(async next => {
      await next.sleep(260);
      if (this.point !== p) return;
      this.wait = null;
      const style = styleFor(frame);
      const bottom = await lowerEdge(p, head.height / style.header);
      if (this.point !== p || p.y >= bottom) return;
      const pane = visiblePane(id);
      if (!pane) return;
      const others = [...headers.values()].filter(h => same(h.point, p));
      const sample = current => previewAt(terminalRows, current, p, head, others, bottom, style);
      const match = sample(pane);
      if (!match) return;
      this.overlay = show(forDisplay(match.phrase, alternate), p, bottom, match.scale);
      const until = Date.now() + lifetime;
      this.watch = next.timer.every(300, () => {
        const current = visiblePane(id);
        if (!current || current.terminal !== pane.terminal || Date.now() > until ||
            current.scroll?.offset !== pane.scroll?.offset || current.scroll?.len !== pane.scroll?.len ||
            sample(current)?.phrase !== match.phrase) this.clear();
      });
    });
  }
}
