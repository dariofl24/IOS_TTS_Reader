# Local script fallback for Optimize TTS

Implement the user's requested adaptation of ollama_tts commit
bca9b634cd571e024d4e1e17c68d32197fa02c63.

- Bundle the reference English/Spanish JS modules and default pronunciation dictionary unchanged in ReaderCore. Evaluate them with JavaScriptCore, passing manuscript text as data.
- Verify exact parity with the reference commit's golden fixtures, plus warnings, literal/whole-word pronunciations and unsupported language handling.
- When Apple Intelligence is unavailable, run these rules locally using the selected reader language. Preserve the existing Apple model path and expose ChatGPT/Claude as an explicit alternative.
- Apply complete results through the existing restoration/report flow. Preserve prepared text during playback; editing or restoring returns to ordinary cleanup.
- Verify core tests, unavailable-model fallback UI and both languages, existing handoff/playback regressions, and simulator/device builds.

Defaults: use the reference seed dictionary, without adding a pronunciation editor or server dependency. Python and Node are not required on the device. This is rule-based preparation rather than the full semantic transformations of tts_enhance.md.

## Completed verification

- 42 Swift tests pass, including exact fixture parity in JavaScriptCore.
- All 12 iPhone UI tests pass, including automatic fallback for English and Spanish, reporting/restoration, existing handoff and real speech regressions.
- Debug simulator, Release simulator, and unsigned Release iPhone builds pass.
- All five packaged assets match the source commit; iOS 18 target and bundled speech hashes are retained.
- Independent review: no blocking findings. Existing pause timing matches the reference web player; synchronous JavaScript finishes before acknowledging cancellation, with canceled results discarded safely.
- Physical-device validation remains outstanding; no device is connected.
