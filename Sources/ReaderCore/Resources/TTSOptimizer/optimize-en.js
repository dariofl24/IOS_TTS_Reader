// English text -> plain text the Phonon model reads well. Port of preparar_tts_en.py.
// Rules (numbers, times, dates, acronyms, punctuation) are built in; pronunciations come from the editable lexicon.
const { WORD, S, E, cap, upFirst, applyLexicon, headings, assemble, leftovers } = require('./optimize-common');

const ONES = 'zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen'.split(' ');
const TENS = { 2: 'twenty', 3: 'thirty', 4: 'forty', 5: 'fifty', 6: 'sixty', 7: 'seventy', 8: 'eighty', 9: 'ninety' };
const ORD = { one: 'first', two: 'second', three: 'third', five: 'fifth', eight: 'eighth', nine: 'ninth', twelve: 'twelfth' };
const MONTHS = 'January|February|March|April|May|June|July|August|September|October|November|December';
const ACRO = new Set(['BKA', 'BND', 'MAD', 'CIA', 'SIS', 'DGSE', 'ICE', 'VIP', 'IP', 'IT', 'FBI', 'UPS', 'IRS', 'DS', 'SIM']);
const ROMAN = { I: 1, II: 2, III: 3, IV: 4, V: 5, VI: 6, VII: 7, VIII: 8, IX: 9, X: 10, XI: 11, XII: 12, XIII: 13, XIV: 14, XV: 15, XVI: 16 };
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

function num(n) {
    if (n < 20) return ONES[n];
    if (n < 100) return TENS[Math.floor(n / 10)] + (n % 10 ? `-${ONES[n % 10]}` : '');
    if (n < 1000) return `${ONES[Math.floor(n / 100)]} hundred` + (n % 100 ? ` and ${num(n % 100)}` : '');
    return `${num(Math.floor(n / 1000))} thousand` + (n % 1000 ? (n % 1000 < 100 ? ' and ' : ' ') + num(n % 1000) : '');
}

function ordinal(n) {
    const w = num(n);
    const i = w.lastIndexOf('-');
    const head = i >= 0 ? w.slice(0, i) : '', last = i >= 0 ? w.slice(i + 1) : w;
    const o = has(ORD, last) ? ORD[last] : last.endsWith('y') ? last.slice(0, -1) + 'ieth' : last + 'th';
    return head ? `${head}-${o}` : o;
}

const two = n => (n === 0 ? 'hundred' : n < 10 ? `oh ${ONES[n]}` : num(n));

function year(y) {
    if (y >= 2000 && y < 2010) return 'two thousand' + (y % 100 ? ` and ${ONES[y % 100]}` : '');
    return `${num(Math.floor(y / 100))} ${two(y % 100)}`;
}

function decade(y) {
    const w = year(y).split(' ');
    const last = w[w.length - 1];
    w[w.length - 1] = last.endsWith('y') ? last.slice(0, -1) + 'ies' : last + 's';
    return w.join(' ');
}

function clock(h, miStr, ap) {
    const mi = Number(miStr);
    if (ap || h.length === 1) {
        const s = mi ? `${num(Number(h))} ${two(mi)}`.trim() : !ap ? `${num(Number(h))} o'clock` : num(Number(h));
        return s + (ap ? ` ${ap.toUpperCase()} M` : '');
    }
    const hh = Number(h);
    const hs = hh === 0 ? 'zero zero' : h.startsWith('0') ? `oh ${ONES[hh]}` : num(hh);
    return `${hs} ${two(mi)}`;
}

const spell = d => [...d].map(c => ONES[Number(c)]).join(' ');
const intWords = s => (s.length > 15 ? spell(s) : num(Number(s)));

function numbers(t) {
    t = t.replace(new RegExp(`${S}(\\d{1,2}):(\\d{2})(?:\\s*([ap])\\.m\\.)?`, 'gu'), (_, h, mi, ap) => clock(h, mi, ap));
    t = t.replace(new RegExp(`${S}((?:19|20)\\d0)s${E}`, 'gu'), (_, y) => decade(Number(y)));
    t = t.replace(new RegExp(`${S}(${MONTHS}) (\\d{1,2})${E}(?!\\d)`, 'gu'), (_, m, d) => `${m} ${ordinal(Number(d))}`);
    t = t.replace(new RegExp(`${S}(\\d{1,2}) (${MONTHS})${E}`, 'gu'), (_, d, m) => `${ordinal(Number(d))} ${m}`);
    t = t.replace(new RegExp(`${S}(1[89]\\d\\d|20\\d\\d)${E}`, 'gu'), (_, y) => year(Number(y)));
    t = t.replace(new RegExp(`${S}\\d+${E}`, 'gu'), m => intWords(m));
    return t;
}

const PAREN = /\s*[([]([^)\]]*)[)\]]/gu;

function clean(p) {
    p = p.replace(/^>\s*/, '').replace(/\*/g, '').replace(/_/g, '');
    p = p.replace(new RegExp(`${S}([ap])\\.m\\.`, 'gu'), (_, a) => `${a.toUpperCase()} M`);
    p = p.replace(new RegExp(`${S}(Mr|Mrs|Dr|MR)\\.?(?=\\s)`, 'gu'), (_, k) => ({ Mr: 'Mister', MR: 'Mister', Mrs: 'Missus', Dr: 'Doctor' })[k]);
    p = p.replace(new RegExp(`${S}([A-Z])\\.(?=\\s*[A-Z]\\.)`, 'gu'), '$1');
    p = p.replace(new RegExp(`(?<![${WORD}.])([A-Z])\\.(?=[\\s,—”’*]*(?:[,—]|$|[a-z]|[A-Z][a-z]+(?!\\s+[A-Z]?[a-z])))`, 'gu'), '$1');
    p = p.replace(new RegExp(`${S}[A-Z]{2,}${E}`, 'gu'), m => (ACRO.has(m) ? [...m].join(' ') : !has(ROMAN, m) ? cap(m) : m));
    p = p.replace(/‘([^‘]*?)’(?![A-Za-z])/gu, '$1').replace(/’/g, "'");
    p = p.replace(PAREN, ', $1,');
    p = p.replace(/["“”]/g, '');
    p = p.replace(/\s*—\s*([.,;:?!])/g, '$1');
    p = p.replace(/([.?!:;,])\s*—\s*/g, '$1 ');
    p = p.replace(/\s*[—–]\s*/g, ', ');
    p = p.replace(/,\s*([.?!;:])/g, '$1').replace(/([.?!])\s*,/g, '$1').replace(/,\s*,/g, ',');
    p = p.replace(/:\s*,\s*/g, ': ').replaceAll('….', '…');
    p = p.replace(/\s{2,}/g, ' ').trim().replace(/^[, ]+/, '').replace(/[,;]+$/, '').trim();
    p = upFirst(p);
    return /[.?!:…]$/.test(p) ? p : p + '.';
}

function heading(s, title) {
    s = s.replace(/^#+\s*/, '');
    const m = /^([IVX]+)(?:\.|\s+—|\s*$)\s*(.*)$/.exec(s);
    if (m && has(ROMAN, m[1])) {
        const n = num(ROMAN[m[1]]);
        s = (title ? cap(n) : `Part ${n}`) + '.' + (m[2] ? ` ${m[2]}` : '');
    }
    return s;
}

const LEFTOVER = new RegExp(`\\d|[#*_>/+%=&@\\[\\]{}|()"“”‘’—–]|${S}[A-Z]{2,}${E}|${S}(?:Mr|Mrs|Dr|approx|min)\\.|${S}[ap]\\.m\\.`, 'gu');

// -> { text, warnings }. `warnings` lists characters/words that the rules could not convert.
function optimize(input, lexicon) {
    let t = String(input);
    t = applyLexicon(t, lexicon);
    t = headings(t, heading);
    t = numbers(t);
    const out = assemble(t, clean);
    return { text: out + '\n', warnings: leftovers(out, LEFTOVER) };
}

module.exports = { optimize, num, ordinal, year, clock };
