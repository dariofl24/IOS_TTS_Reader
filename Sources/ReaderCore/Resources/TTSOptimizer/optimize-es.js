// Spanish text -> plain text the Phonon model reads well. Port of prepare_text_es.py.
// Rules (numbers, times, dates, titles, acronyms, punctuation) are built in; pronunciations come from the editable lexicon.
const { WORD, S, E, cap, upFirst, applyLexicon, headings, assemble, leftovers } = require('./optimize-common');

const UNI = ('cero uno dos tres cuatro cinco seis siete ocho nueve diez once doce trece catorce quince dieciséis diecisiete ' +
    'dieciocho diecinueve veinte veintiuno veintidós veintitrés veinticuatro veinticinco veintiséis veintisiete ' +
    'veintiocho veintinueve').split(' ');
const TENS = { 3: 'treinta', 4: 'cuarenta', 5: 'cincuenta', 6: 'sesenta', 7: 'setenta', 8: 'ochenta', 9: 'noventa' };
const HUND = { 1: 'ciento', 2: 'doscientos', 3: 'trescientos', 4: 'cuatrocientos', 5: 'quinientos', 6: 'seiscientos', 7: 'setecientos', 8: 'ochocientos', 9: 'novecientos' };
const MONTHS = 'enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre';
const ACRO = new Set(['BKA', 'BND', 'MAD', 'CIA', 'SIS', 'DGSE', 'ICE', 'VIP', 'IP', 'TI', 'FBI', 'UPS', 'IRS', 'DS', 'SIM']);
const ROMAN = { I: 1, II: 2, III: 3, IV: 4, V: 5, VI: 6, VII: 7, VIII: 8, IX: 9, X: 10, XI: 11, XII: 12, XIII: 13, XIV: 14, XV: 15, XVI: 16, XVII: 17, XVIII: 18, XIX: 19, XX: 20, XXI: 21 };
const TITLES = { Sr: 'señor', Sra: 'señora', Srta: 'señorita', Sres: 'señores', Dr: 'doctor', Dra: 'doctora', Lic: 'licenciado', Ing: 'ingeniero', Gral: 'general', Cnel: 'coronel', Ud: 'usted', Uds: 'ustedes' };
const CAPS = 'A-ZÁÉÍÓÚÑÜ';
const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

// "veintiuno mil" -> "veintiún mil", "uno millones" -> "un millones"
function apocope(s) {
    if (s.endsWith('veintiuno')) return s.slice(0, -9) + 'veintiún';
    return s.endsWith('uno') ? s.slice(0, -3) + 'un' : s;
}

function num(n) {
    if (n < 30) return UNI[n];
    if (n < 100) { const t = Math.floor(n / 10), u = n % 10; return TENS[t] + (u ? ` y ${UNI[u]}` : ''); }
    if (n === 100) return 'cien';
    if (n < 1000) { const h = Math.floor(n / 100), r = n % 100; return HUND[h] + (r ? ` ${num(r)}` : ''); }
    if (n < 1e6) {
        const m = Math.floor(n / 1000), r = n % 1000;
        return (m === 1 ? 'mil' : `${apocope(num(m))} mil`) + (r ? ` ${num(r)}` : '');
    }
    const m = Math.floor(n / 1e6), r = n % 1e6;
    return (m === 1 ? 'un millón' : `${apocope(num(m))} millones`) + (r ? ` ${num(r)}` : '');
}

const spell = d => [...d].map(c => UNI[Number(c)]).join(' ');
const intWords = s => (s.length > 15 ? spell(s) : num(Number(s)));

function decimal(whole, frac) {
    const f = frac.startsWith('0') || frac.length > 2 ? spell(frac) : num(Number(frac));
    return `${intWords(whole)} coma ${f}`;
}

function clock(whole, h, mi, ap) {
    h = Number(h); mi = Number(mi);
    if (h > 24 || mi > 59) return whole;
    const night = h === 0 && !ap;
    let hw = h <= 12 || ap ? num(h === 0 ? 12 : h) : num(h);
    if (h === 1) hw = 'una';
    const art = hw === 'una' ? 'la' : 'las';
    let s;
    if (h > 12 && !ap) { // 24-hour reading: "las veintitrés cuarenta"
        s = mi === 0 ? `${hw} horas` : `${hw} ${mi >= 10 ? num(mi) : 'cero ' + num(mi)}`;
    } else {
        s = hw + (mi ? ` y ${num(mi)}` : '');
    }
    if (ap) {
        if (ap === 'p') s += h === 12 ? ' del mediodía' : h < 8 ? ' de la tarde' : ' de la noche';
        else s += h === 12 || h < 6 ? ' de la madrugada' : ' de la mañana';
    } else if (night) s += ' de la noche';
    return `${art} ${s}`;
}

const AFTER_CLOCK = new RegExp(`^\\s*(?:$|[${CAPS}¿¡—\\d])`, 'u');

function numbers(t) {
    t = t.replace(new RegExp(`${S}\\d{1,3}(?:\\.\\d{3})+${E}`, 'gu'), m => m.replaceAll('.', '')); // 1.200 -> 1200
    t = t.replace(new RegExp(`(\\+)?${S}(\\d+(?:,\\d+)?)\\s?%`, 'gu'), // +6% / 14% / 0,4%
        (_, plus, n) => (plus ? 'más ' : '') + (n.includes(',') ? n.replace(/(\d+),(\d+)/g, (__, a, b) => decimal(a, b)) : intWords(n)) + ' por ciento');
    t = t.replace(new RegExp(`${S}(?:las?\\s+)?(\\d{1,2}):(\\d{2})(?:\\s*([ap])\\.\\s?m\\.)?`, 'gu'), // keep the sentence period eaten by "p. m."
        (m, h, mi, ap, off, str) => clock(m, h, mi, ap) + (ap && AFTER_CLOCK.test(str.slice(off + m.length)) ? '.' : ''));
    t = t.replace(new RegExp(`${S}(\\d+),(\\d+)${E}`, 'gu'), (_, a, b) => decimal(a, b));
    t = t.replace(new RegExp(`${S}1 de (${MONTHS})${E}`, 'giu'), 'primero de $1');
    t = t.replace(new RegExp(`${S}([A-Za-z])(\\d+)${E}`, 'gu'), '$1 $2'); // P3 -> P 3
    t = t.replace(new RegExp(`${S}(\\d+)([A-Za-z])${E}`, 'gu'), '$1 $2'); // 2A -> 2 A
    t = t.replace(new RegExp(`${S}\\d+${E}`, 'gu'), m => intWords(m));
    t = t.replace(new RegExp(`${S}(siglos?)\\s+([IVXL]+)(?:\\s+y\\s+([IVXL]+))?${E}`, 'gu'), // siglo XX -> siglo veinte
        (m, sig, a, b) => has(ROMAN, a) && (!b || has(ROMAN, b)) ? `${sig} ${num(ROMAN[a])}` + (b ? ` y ${num(ROMAN[b])}` : '') : m);
    return t;
}

const TITLE_RE = new RegExp(`${S}(${Object.keys(TITLES).join('|')})\\.(?=\\s)`, 'gu');

function clean(p) {
    p = p.replace(/^>\s*/, '').replace(/\*/g, '').replace(/_/g, '');
    p = p.replace(/^[—–-]\s*/, ''); // dialogue dash at the start of a line
    p = p.replace(TITLE_RE, (_, k, off, str) => {
        const before = str.slice(0, off);
        return !before.trim() || '.?!¿¡'.includes(before.trimEnd().slice(-1)) ? cap(TITLES[k]) : TITLES[k];
    });
    p = p.replace(new RegExp(`${S}([A-Z])\\.(?=\\s*[A-Z]\\.)`, 'gu'), '$1');
    p = p.replace(new RegExp(`(?<![${WORD}.])(?<![A-Z] )([A-Z])\\.(?=[\\s,—”’*]*(?:[,—]|$|[a-zñáéíóú]|[A-Z][a-zñáéíóú]+(?!\\s+[A-Z]?[a-zñáéíóú])))`, 'gu'), '$1');
    p = p.replace(new RegExp(`${S}[${CAPS}]{2,}${E}`, 'gu'), m => (ACRO.has(m) ? [...m].join(' ') : !has(ROMAN, m) ? cap(m) : m));
    p = p.replace(/‘([^‘]*?)’(?![A-Za-z])/gu, '$1').replace(/’/g, "'");
    p = p.replace(/\s*[([]([^)\]]*)[)\]]/gu, ', $1,');
    p = p.replace(/["“”«»]/g, '');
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
        s = (title ? cap(n) : `Parte ${n}`) + '.' + (m[2] ? ` ${m[2]}` : '');
    }
    return s;
}

const LEFTOVER = new RegExp(`\\d|[#*_>/+%=&@\\[\\]{}|()"“”«»‘’—–]|${S}[${CAPS}]{2,}${E}|${S}(?:Sr|Sra|Dr|Dra|aprox|min)\\.|${S}[ap]\\.\\s?m\\.`, 'gu');

// -> { text, warnings }. `warnings` lists characters/words that the rules could not convert.
function optimize(input, lexicon) {
    let t = String(input);
    t = applyLexicon(t, lexicon);
    t = headings(t, heading);
    t = numbers(t);
    const out = assemble(t, clean);
    return { text: out + '\n', warnings: leftovers(out, LEFTOVER) };
}

module.exports = { optimize, num, clock };
