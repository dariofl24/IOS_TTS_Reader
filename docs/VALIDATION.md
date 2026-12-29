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
