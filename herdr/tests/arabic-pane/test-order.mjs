import assert from 'node:assert/strict';
import { forDisplay, flip, directionScore } from '../../mods/arabic-pane/order.js';
import { phraseAt } from '../../mods/arabic-pane/grid.js';

const displayed = 'تظَفِحُ';
const intended = 'حُفِظَت';
assert.equal(forDisplay(displayed),intended);
assert.equal(forDisplay(intended),intended);
assert.equal(forDisplay(displayed,true),displayed);
assert.equal(forDisplay(intended,true),displayed);
assert.equal(forDisplay("ةيناث ١٢"),"١٢ ثانية");
assert.equal(forDisplay("ةيناث 12"),"12 ثانية");
assert.equal(forDisplay("مُكْيَلَع مُاَلَّسلا".normalize()),flip("مُكْيَلَع مُاَلَّسلا".normalize()));
const testPhrases = [
  intended, 'حُفِظَت التغييرات', '١٢ ثانية', 'بدون بطاقات', 'السَّلَامُ عَلَيْكُمْ',
  'مرحبًا', 'البطاقات', 'ابدأ', 'المتابعة', 'رصيدك ١٢٣٫٤٥', 'بسم الله الرحمن الرحيم',
  'كلمة', 'وَالشَّمْسِ وَضُحَاهَا', '١٠:٣٠ صباحًا', 'السرقة والدرع · ١٢ ثانية', 'هل أنت بخير؟'
];
for(const x of testPhrases){
  assert.equal(flip(flip(x)),x);
  assert.equal(forDisplay(x),x);
  assert.equal(forDisplay(flip(x)),x);
  assert.equal(directionScore(flip(x)), -directionScore(x));
}
for (const word of ['تابع','بسم','سلام','رصيد','يرتب']) {
  assert.equal(forDisplay(word),word);
  assert.equal(forDisplay(word,true),flip(word));
}
const cells = [...new Intl.Segmenter('ar').segment("[OK] " + displayed + " (2 ms)")].map(({segment:text}) => ({text}));
for(const col of [5,6,7,8]) assert.equal(forDisplay(phraseAt(cells,(col+0.5)/cells.length)),intended);
assert.equal(phraseAt(cells,0.08),null);
const logLine = [...'[INFO] تم حفظ الملف'].map(text => ({text}));
for (const col of [7, 10, 14]) {
  assert.equal(forDisplay(phraseAt(logLine, (col + 0.5) / logLine.length)), 'تم حفظ الملف');
}
console.log('PASS – log messages and vowel marks, two input directions, Arabic and Latin digits, time, decimal, mixed line, override');
