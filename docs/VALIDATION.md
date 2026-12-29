# Verification record — November 19, 2026

Environment: Apple silicon; macOS 26.5.2; Xcode 26.6; Swift 6.3.3; iOS 26.5 SDK/runtime. All app configurations target **iOS 18.0**. An iOS 18 simulator runtime is not installed, so runtime checks use iOS 26.5.

For current Xcode 27 launch instructions, see [Run on an iOS simulator](../README.md#run-on-an-ios-simulator).

## Build and resource verification

| Check | Result |
| --- | --- |
| Upstream `./ios/build-xcframework.sh` | Passed: iPhone, simulator, Mac and Catalyst arm64 slices |
| Multilingual `export_coreml` with authenticated access | Passed |
| Pinned public English/Spanish voices | 62 exported, using model-compatible embeddings |
| Debug arm64 simulator | Passed |
| Release arm64 simulator | Passed |
| Debug unsigned arm64 iPhone | Passed |
| Release unsigned arm64 iPhone | Passed |
| Exported/bundled resource sizes and SHA-256 hashes | Passed: 70 manifest files |
| Opaque `Models` folder packaging | Passed in all four configurations; two `.mlpackage` directories, no flattened/compiled model resources |
| MinimumOSVersion and background-audio declaration | Passed in all four configurations |
| Deterministic Xcode project regeneration; shell syntax | Passed |

The multilingual bundle supports English, Spanish, French, German and Portuguese; the app deliberately exposes English and Spanish to match the requested Reader. It occupies approximately 134 MiB before installed and compiled copies. Source/model/voice revisions are recorded in MODEL_PROVENANCE.json and VOICE_PROVENANCE.json. Credentials are not bundled.

## Automated tests

- **25 Swift tests passed:** Markdown/punctuation cleanup, paragraphs and gaps, bounded splitting, Unicode cursor mapping, end-of-text restart, heading highlight ranges, oversized composed Unicode characters, voice filtering/defaults, nullable character-voice metadata, real UTF-8/UTF-16 file reads, unsupported/invalid files, playback draining, pause/resume, preview replacement, serialized cancellation, interruption reactivation and stale completions.
- Audio-player tests use a real AVAudioEngine with silent PCM. The Stop regression races cancellation against streaming for 2,000 iterations and verifies no late audio remains scheduled.
- **iPhone 17 Pro UI: five tests passed.** Real English and Spanish synthesis to audible completion; pause/resume; text editing/Clear; voice comparison; missing-model retry; landscape and largest accessibility text size.
- **iPad Pro 11-inch (M5) UI: five tests passed.** The same complete suite, including actual English/Spanish inference, pause/resume, landscape, accessibility size, editing and error recovery.
- **iPhone 13 UI: five tests passed** on iOS 26.5 after the My TTS Reader rename/icon update: actual English/Spanish streaming and pause/resume, editing/Clear/voice comparison, missing-model recovery, landscape and largest accessibility text size. Result bundle: `.build-logs/iPhone13-UI.xcresult`.
- **Focused reading update:** all six iPhone 13 UI tests passed, including automatic Voice collapse, at least 10% more editor area, preserved layout while paused, restoration on Stop, and unchanged voice-preview controls. The same focused-reading regression passed on iPad, where the editor becomes full width. Playback-completion restoration is also exercised by the existing English/Spanish test. Screenshots were inspected.
- First-use Core ML compilation produced writable `.mlmodelc` artifacts in Application Support. Later app launches reuse installed/compiled models. Real speech tests use the exported bundled weights, not a mock or generated WAV.
- Landscape/accessibility screenshots were inspected. Early assertions missed clipping because the accessibility window extended beyond the physical display; the regression now checks physical screenshot bounds. Scrollable content and adaptive player rows keep playback controls visible.

Full command output and `.xcresult` bundles remain under `.build-logs`, `DerivedData/Logs/Test`, and `.verification-build`.

## Review fixes verified

A fresh reviewer found four Important issues. Each was reproduced, fixed, and covered by passing regressions: an oversized Unicode grapheme could loop forever; synthesized heading punctuation mapped to the wrong source character; a stream could enqueue after Stop; and fresh playback after interruption could leave audio inactive. Visual inspection also promoted landscape/accessibility clipping to a required fix. The exporter now creates its backup-log parent for clean-checkout reproducibility.

## Physical-device checks remaining

No signing identity or connected iPhone was available. Unsigned device builds establish compilation/linking, not device execution. These checks require a signed installation:

1. Listen to English/Spanish voices on the Neural Engine, including cold and subsequent loading.
2. Read a long document with the screen locked and while switching apps; verify lock-screen play/pause/stop.
3. Interrupt with a phone call, then explicitly resume; also test Stop followed by a new reading or preview.
4. Disconnect wired/Bluetooth headphones and confirm speech stays paused until explicit resume.
5. Exercise Files-provider selection/security scopes and iPad drag/drop with personal documents. Actual file decoding/type errors are covered by automated real-file tests; third-party Files providers were not automated.
6. Verify VoiceOver interaction and speech output on hardware. Dynamic Type and accessibility identifiers were exercised in simulator UI tests; a full VoiceOver audit is not claimed.

No App Store submission, team configuration, production signing, or distribution was performed.

## Optimize TTS update

- **37 Swift tests passed**, including prompt preparation, speech/report extraction, rejection of malformed reports, legitimate manuscript headings, Unicode-safe sentence chunking, ordered context retries, cancellation/failure preservation, exact UTF-8 attachment contents, and pending snapshot recovery.
- **11 iPhone 13 UI tests passed** on iOS 26.5. This includes the six existing reader/playback checks and five optimization checks: application/report/restoration, cancellation, external handoff recovery and paste conflict confirmation, replacement of old pending attachments, and malformed/conflicting results pasted from the handoff sheet. Result bundle: `DerivedData/Logs/Test/Test-PhononReader-2026.11.19_17-44-21--0600.xcresult`.
- **Four focused iPad Pro 11-inch (M5) UI tests passed**: handoff-sheet pasting, landscape layout, expanded reading, and optimization followed by actual Phonon speech to completion, report viewing, and restoration. The last check injects deterministic optimized text but uses the real bundled speech engine. Result bundle: `DerivedData/Logs/Test/Test-PhononReader-2026.11.19_17-51-16--0600.xcresult`.
- Debug simulator, Release simulator, and unsigned Release iPhone builds passed. All retain the iOS 18 deployment target. Foundation Models is weak-linked (`LC_LOAD_WEAK_DYLIB`) and gated by runtime availability.
- The bundled optimization prompt matches the root `tts_enhance.md` byte-for-byte. Project regeneration is deterministic; the speech resource verifier still validates all 70 model files and 62 voices. Landscape and accessibility screenshots were inspected.
- Independent review found stale attachment/original snapshots, potential report leakage, sentence fragmentation, and a sheet-presentation path needing coverage. Regressions now cover these. Pasting from the handoff sheet dismisses it before parsing and presenting errors/confirmation. Continue Handoff also works after clearing the current editor.
- Implementation choice: preserve whole sentences rather than splitting them at word boundaries, because the authoritative prompt prohibits sentence splitting. If an indivisible sentence and the full prompt cannot fit on-device, the user can select the external handoff. Chunk outputs retain source boundary whitespace rather than inserting new paragraphs between arbitrary sections.

### Optimization checks requiring hardware

No physical device is connected. Actual Apple Intelligence generation quality, runtime memory/performance, and real ChatGPT/Claude attachment acceptance remain unverified. UI optimization tests inject a deterministic service; they do not establish Apple's model output quality. On a supported signed device, test both English and Spanish, a multi-section document, model unavailable/disabled/not-ready states, and cancellation during generation. On a device with ChatGPT or Claude installed, verify Copy Prompt & Share Text, Save Attachment, manual prompt pasting/sending, copying the answer back, and restoration after termination. iOS 18 runtime behavior also remains unverified because only the iOS 26.5 simulator runtime is installed.

## Local script fallback — November 26, 2026

The automatic fallback now uses the deterministic English/Spanish JavaScript rules from the user's `ollama_tts` commit `bca9b634cd571e024d4e1e17c68d32197fa02c63`, including its default pronunciation dictionary. The five source assets are copied unchanged and evaluated with JavaScriptCore; manuscript input is passed as a function argument, never evaluated as code. No Python, Node, Ollama, network service, or additional LLM is needed on the device. The selected reader language chooses the rules. ChatGPT/Claude remains a manual alternative.

Prepared text bypasses ordinary Markdown cleanup when building speech passages. Editing and restoration reset that state. Contexts are isolated per operation, work runs off the UI thread, and cancellation discards results before application; a currently executing synchronous script finishes before its task can acknowledge cancellation.

The new core tests match the reference English and Spanish fixtures byte-for-byte, verify numbers/dates/times and pronunciation boundaries, report leftovers, reject unsupported languages, treat executable-looking input as text, and preserve prepared-text highlights. The standalone pronunciation editor from the web app is outside this change; the bundled defaults are used.

November 26 verification: **42 Swift tests passed** and the full **12-test iPhone 13 UI suite passed** on iOS 26.5, including automatic script optimization in both English and Spanish, warning/report viewing, restoration, existing external handoff recovery, and real speech playback. Result bundle: `DerivedData/Logs/Test/Test-PhononReader-2026.11.26_13-55-36--0600.xcresult`. Debug simulator, Release simulator, and unsigned Release iPhone builds passed. All five packaged source assets match the reference commit byte-for-byte; MinimumOSVersion remains 18.0; the speech verifier still validates all 70 model files and 62 voices. Independent review found no blocking issues. Existing 250 ms paragraph / 50 ms intra-paragraph pause timing is retained, matching the reference web reader; the scripts' extra blank lines do not add a distinct pause duration. No physical device is connected, so hardware runtime checks remain outstanding.

### Apple-response failure recovery

Automatic optimization now falls back to the local preparation scripts when an Apple request fails, not only when its initial availability check fails. This includes malformed/truncated answers and context-capacity errors. Recovery restarts from the entire original source, retains restoration, and identifies the fallback in the report. Cancellation bypasses recovery and never applies a local result after canceling. Strict response validation remains in place for manually pasted external results.

Verification: the controlled malformed-Apple-response regression failed before recovery was implemented and passed afterward. All four focused UI checks passed: actual simulator backend selection, malformed response fallback/report/restoration, cancellation, and unavailable-model English/Spanish fallback. All 42 core tests and the unsigned Release iPhone build passed. Focused result bundle: `DerivedData/Logs/Test/Test-PhononReader-2026.11.26_14-08-52--0600.xcresult`.

### Keyboard-related blank-screen hang

A live process sample identified the main thread reentering SwiftUI's responder graph from `StoryEditor.updateUIView` → `UITextView.setEditable` → `resignFirstResponder`, ending in an AttributeGraph update cycle. The keyboard-open optimization regression reproduced the app-event-loop timeout before the fix. Editability now updates only when necessary, on a subsequent MainActor task using the latest model state, outside the current SwiftUI graph update. All three focused UI checks passed afterward: optimization with the keyboard open followed by restoration/typing, cancellation, and real reading/voice-layout behavior. The unsigned Release iPhone build also passed. The user's pending document snapshot was backed up before testing and restored afterward.

## Removal of external optimization

Removed the ChatGPT/Claude option, attachment sharing/export, prompt copying, pasted-result controls, replacement dialogs, and external error actions. Optimize TTS now uses only Apple Intelligence or the automatic local-rule fallback. Old saved text is still recovered without restoring the removed workflow; clearing/importing a document clears that legacy recovery record. Removed obsolete external-handoff UI tests and added absence checks to the existing local-optimization test. All 42 core tests, four focused UI checks (local English/Spanish, malformed-model recovery, keyboard-open responsiveness, reading layout), and the unsigned Release iPhone build passed.
