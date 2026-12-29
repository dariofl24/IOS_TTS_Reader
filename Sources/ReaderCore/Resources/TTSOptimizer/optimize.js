// optimize(text, lang, lexicon) -> { text, warnings }
const en = require('./optimize-en');
const es = require('./optimize-es');

function optimize(text, lang, lexicon) {
    return (lang === 'es' ? es : en).optimize(text, lexicon);
}

module.exports = { optimize };
