import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { previewAt } from '../../mods/arabic-pane/grid.js';
import { forDisplay } from '../../mods/arabic-pane/order.js';
const source = readFileSync(new URL('../../mods/arabic-pane/hover.js',import.meta.url), 'utf8');
const readMod = Function('api', 'previewAt', 'forDisplay',
  'const { div,appHome,readTextFile,panes,focused,terminalRows,openOverlay,closeOverlay,settings,layout,appWindow } = api;\n' +
  source.replace(/^import .*$/gm,'').replace(/^export /gm,'') + '\nreturn { Hover, boundary, armPopup, bubble };');
let active = true, visible = true, tab = 'tab1', scrollOffset = 30, invokes = 0, overlay, closed = 0, marker;
const api = {
  appHome: () => '/fixture', readTextFile: async () => JSON.stringify({state:'windowed',bounds:[0,0,1300,1222]}),
  div: () => ({id(){return this},size_full(){return this},on_window_mouse_move(fn){marker=fn}}),
  panes: () => [{pane:'pane1',tab:'tab1',terminal:'t1',focused:true,scroll:{offset:scrollOffset,len:60}}],
  appWindow: () => ({active,visible}), focused: () => ({tab,pane:'pane1'}),
  settings: () => ({zoom:1}), layout: () => ({}),
  openOverlay: spec => { assert.ok(!overlay); overlay = spec; return 'fake-window' },
  closeOverlay: id => { assert.equal(id,'fake-window'); overlay=undefined; closed++ },
  terminalRows: (terminal,from,n) => {
    assert.ok(active && visible && tab=='tab1');
    assert.equal(terminal,'t1'); assert.ok(n<=3); invokes++;
    return {total:200,rows:Array.from({length:n},(_,i) => ({
      cells: [...(from+i===80?'123456789 text السرقة والدرع':'nothing').padEnd(100)].map(text=>({text,wide:false}))
    }))};
  }
};
const { Hover, boundary, armPopup } = readMod(api,previewAt,forDisplay);
const hover = new Hover();
boundary();
let waiting,watch;
function task(fn) { return {cancel(){this.cancelled=true},async run(){if(!this.cancelled) await fn(cx)}} }
const cx={
  spawn(fn){return waiting=task(fn)}, async sleep(ms){assert.equal(ms,260)},
  timer:{every(ms,fn){return watch=task(fn)}}
};
function move(x=415,y=1002,button,mark=true) {
  const position={x,y};
  if(mark) marker({position,local_position:{x:x-250,y:y-1194},bounds:{width:1024,height:0}});
  hover.move({position,local_position:{x:x-250,y:y-51},bounds:{width:868,height:30},pressed_button:button},cx,'pane1',{});
}
move();
assert.ok(!overlay && !invokes);
const first=waiting;
move(419);
await first.run();
assert.equal(invokes,0);
await waiting.run();
assert.equal(overlay?.props.phrase,'السرقة والدرع');
assert.equal(overlay.kind,'window');
assert.ok(!overlay.key && !overlay.keep);
move(420);
assert.equal(closed,0);
move(419,1002,'left');
assert.equal(closed,1);
move(418,1002,undefined,false);
await waiting.run();
assert.ok(overlay);
scrollOffset++;
await watch.run();
assert.equal(closed,2);
scrollOffset--;
move();
active=false;
await waiting.run();
assert.equal(overlay,undefined);
active=true;
move();
await waiting.run();
assert.ok(overlay);
visible=false;
await watch.run();
assert.equal(closed,3);
visible=true;
move();
await waiting.run();
tab='tab2';
await watch.run();
assert.equal(closed,4);
tab='tab1';
move();
await waiting.run();
hover.close();
assert.equal(closed,5);
assert.equal(overlay,undefined);
console.log("PASS – dwell, cancellation, movement, drag, activation, scrolling, tab switch, hide, close, window geometry fallback");
// Popup expiry is independent of all header timers, including hot reload.
const popup = {overlay:'fake-window',expires:Date.now()+4000};
let timer;
armPopup(popup,{timer:{after(ms,run){assert.ok(ms>0 && ms<=4000); timer=run;}}});
assert.equal(closed,5);
timer();
assert.equal(closed,6);
armPopup({overlay:'fake-window'},cx);
armPopup({...popup,expires:Date.now()-5000},cx);
assert.equal(closed,8);
console.log('PASS – a popup closes independently, including orphaned, expired and pre-update popups');

// Exercise the handlers with the parent pane already gone.
const actions = {};
function fakeElement() {
  const el = new Proxy({}, {
    get(_, key) {
      return (...args) => {
        if (String(key).startsWith("on_")) actions[key] = args.at(-1);
        if (key === "child" && typeof args[0] === "string") actions.display = args[0];
        return el;
      };
    }
  });
  return el;
}
const ui = readMod({...api,div:fakeElement},previewAt,forDisplay);
const old = {overlay:'fake-window', phrase:'تظَفِحُ'};
ui.bubble(old,{});
assert.deepEqual(actions,{});
ui.bubble({...old, phrase:forDisplay(old.phrase),origin:{x:120,y:200}, expires:Date.now()+4000},{});
assert.equal(actions.display, '\u2067حُفِظَت\u2069');
actions.on_window_mouse_move({position:{x:121,y:201}});
assert.equal(closed,8);
actions.on_window_mouse_move({position:{x:125,y:201}});
assert.equal(closed,9);
actions.on_mouse_down({});
assert.equal(closed,10);
actions.on_mouse_down_out({});
assert.equal(closed,11);
console.log('PASS – preview content and direct dismiss on pointer movement, inside click and outside click');
