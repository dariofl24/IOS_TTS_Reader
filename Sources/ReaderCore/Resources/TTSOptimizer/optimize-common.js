// Helpers shared by optimize-en.js and optimize-es.js (ports of the original Python TTS-prep scripts).

// Python's \b / \w are Unicode-aware, JS's are ASCII-only. These lookarounds are the Unicode equivalents.
const WORD = '\\p{L}\\p{N}_';
const S = `(?<![${WORD}])`; // like a leading \b before a word character
const E = `(?![${WORD}])`;  // like a trailing \b after a word character

const esc = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const cap = s => s.charAt(0).toUpperCase() + s.slice(1).toLowerCase(); // Python str.capitalize()
const upFirst = s => s.charAt(0).toUpperCase() + s.slice(1);
const splitLines = t => t.split(/\r\n|[\n\r\v\f\x1c-\x1e\x85\u2028\u2029]/);

// Pronunciation entries: {from, to, mode}. 'literal' = plain substring replacement (applied first, in order);
// 'word' = whole-word replacement, longest first.
function applyLexicon(t, lexicon) {
    const list = (lexicon || []).filter(e => e && typeof e.from === 'string' && e.from && typeof e.to === 'string');
    for (const e of list) if (e.mode === 'literal') t = t.split(e.from).join(e.to);
    const words = list.filter(e => e.mode !== 'literal').sort((a, b) => b.from.length - a.from.length);
    for (const e of words) t = t.replace(new RegExp(`(?<![${WORD}])${esc(e.from)}(?![${WORD}])`, 'gu'), () => e.to);
    return t;
}

// Rewrites every Markdown heading with heading(line, isFirst).
function headings(t, heading) {
    let n = 0;
    return t.replace(/^#+.*$/gm, m => '#' + heading(m, ++n === 1));
}

// Document loop: blank lines = paragraph pause, two blank lines = long pause (heading / scene break).
function assemble(t, clean) {
    let out = '', prev = null;
    for (const line of splitLines(t)) {
        let s = line.trim();
        if (!s || s === '>') continue;
        if (/^(?:(?:\*\s*){3}|-{3,})$/.test(s)) { prev = 'break'; continue; }
        const head = s.startsWith('#');
        s = clean(s.replace(/^#+/, ''));
        if (out) out += head || prev === 'head' || prev === 'break' ? '\n\n\n' : '\n\n';
        out += s;
        prev = head ? 'head' : 'par';
    }
    return out;
}

const leftovers = (out, re) => [...new Set(out.match(re) || [])].sort();

module.exports = { WORD, S, E, esc, cap, upFirst, splitLines, applyLexicon, headings, assemble, leftovers };
