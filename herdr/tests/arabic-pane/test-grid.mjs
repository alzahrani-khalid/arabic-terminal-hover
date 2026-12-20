import assert from "node:assert/strict";
import { phraseAt, locate, previewAt } from "../../mods/arabic-pane/grid.js";
const segment = new Intl.Segmenter('ar', { granularity: 'grapheme' });
const cells = str => [...segment.segment(str)].map(({segment:g}) => ({text:g === ' ' ? '' : g, wide:/\p{Emoji_Presentation}/u.test(g)}));
function testLine(str, expected) {
  const line = cells(str);
  const width = line.reduce((sum, c) => sum + 1 + c.wide, 0);
  const columns = line.flatMap(cell => Array(cell.wide?2:1).fill(cell));
  for (const [col] of columns.entries()) {
    const match = expected.find(([a,b]) => col >= a && col < b);
    assert.equal(phraseAt(line, (col + .5) / width), match?.[2] ?? null, str + ' @ ' + col);
  }
}
testLine("Tap متابعة now", [[4,10,"متابعة"]]);
testLine("Tap 🟡 ١٢ ثانية then ابدأ!", [[7,15,"١٢ ثانية"],[21,26,"ابدأ!"]]);
testLine("٩٩٩ 120", []);
testLine("English only", []);
testLine("😄 مُتابَعة", [[3,9,"مُتابَعة"]]);
testLine("A السرقة والدرع · ١٢ ثانية B", [[2,26,"السرقة والدرع · ١٢ ثانية"]]);
testLine("where? هنا then هناك", [[7,10,"هنا"],[16,20,"هناك"]]);
assert.equal(phraseAt([],0.5),null);
const style = {padX:14,padY:12,header:30,inset:8,border:1,gap:8,font:14,line:1};
for (const z of [.8,.9,1,1.25,1.5]) {
  const head = {x:250*z, y:51*z, width:868*z, height:30*z};
  const point = { x:head.x + (14 + 18*8.4)*z, y: (51+30+12+50.5*18)*z };
  const bottom = (51 + 30 + 12 + 60 * 18 + 12 + 9) * z;
  const pane = {terminal:'t', scroll:{offset:200,len:60}};
  function read(t,start,n) {
    assert.equal(t,'t');
    assert.ok(n<=3);
    return {total:270, rows:Array.from({length:n},(_,i)=>({cells:cells((start+i===250?"123456789 text السرقة والدرع":"nothing").padEnd(100))}))};
  }
  const match = previewAt(read,pane,point,head,[],bottom,style);
  assert.equal(match?.phrase,'السرقة والدرع');
  assert.equal(match?.row,250);
  assert.equal(previewAt(read,pane,{...point,x:-5},head,[],bottom,style),null);
  assert.equal(previewAt(read,pane,{...point,y:bottom},head,[],bottom,style),null);
  assert.equal(previewAt(read,pane,{...point,y:55*z},head,[],bottom,style),null);
  assert.equal(previewAt(read,null,point,head,[],bottom,style),null);
  assert.equal(previewAt(()=>null,pane,point,head,[],bottom,style),null);
  const alt = {terminal:'t',scroll:null};
  assert.equal(previewAt((t,a,b)=>({...read(t,a+200,b),total:60}),alt,point,head,[],bottom,style)?.row,50);
  const other = {...head,y:(51 + 30 + 12 + 30 * 18 + 12 + 10)*z};
  assert.equal(locate(point,head,[other],bottom,30,style),null);
  assert.equal(locate({...point,y:(51+30+12+20.5*18)*z},head,[other],bottom,30,style).row,20);
}
console.log('PASS – phrase boundaries, wide cells, diacritics, five zoom levels, history, alternate screen, split panes, outside, unavailable views');
const grid=["العربية","English","العربية"];
const atCenter=previewAt((_,from,num) => ({rows:grid.slice(from,from+num).map(line=>({cells:cells(line)}))}),
  {terminal:'test',scroll:{offset:0,len:3}},{x:38,y:69},{x:0,y:0,width:100,height:30},[],117,style);
assert.equal(atCenter,null,'English surrounded by Arabic');
console.log('PASS – no neighboring-row popup over English');
