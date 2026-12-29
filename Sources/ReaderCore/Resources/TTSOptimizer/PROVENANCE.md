# Bundled TTS preparation scripts

Copied unchanged from the user's local ollama_tts repository, commit
bca9b634cd571e024d4e1e17c68d32197fa02c63 (Adds optimize functionality).

Files: optimize.js, optimize-common.js, optimize-en.js, optimize-es.js,
pronunciations.seed.json. These JavaScript ports of preparar_tts_en.py and
prepare_text_es.py are evaluated locally with Apple's JavaScriptCore framework.
The same commit's test/fixtures English and Spanish samples and expected outputs
are retained under Tests/ReaderCoreTests/Fixtures/ScriptOptimizer.

The bundled pronunciation list uses the reference defaults. Editing the web
app's dictionary does not modify this app's bundled copy.
