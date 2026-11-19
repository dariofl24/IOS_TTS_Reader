# Native Reader implementation ledger

Approved plan: native iOS 18 Reader with bundled multilingual Phonon, full Reader parity and background playback; no Batch or audio-file export.

Environment: empty app workspace, no parent Git repository; work stays in the user-specified directory. Xcode 26.6, Swift 6.3.3, iOS SDK/runtime 26.5. No Rust, no detected Hugging Face credentials, no signing identities or physical devices.

Tasks:
1. Build Phonon core and attempt authenticated multilingual model export.
2. Test and implement text cleaning, passages, source mapping, voices and playback lifecycle.
3. Extend PhononPlayer for pause/resume, audio position and draining.
4. Build SwiftUI Reader, file import, app state, background/remote controls.
5. Build Debug/Release simulator and unsigned device; test UI and report model/device limits.

Pre-flight: Reader text ranges use UTF-16, matching UITextView. Playback requires scheduled sample counts rather than generation completion. Model bundle must remain an opaque folder resource. Multilingual access is an external prerequisite.

Ruling: use workspace-local Rust rather than change the user's shell — preserves the requested build while keeping installation reproducible.
Ruling: keep app source as a normal Xcode project and pure logic as local ReaderCore Swift package — allows fast model-independent tests and native app builds.

Task 1: upstream revision ce2b35c09206596365d12eac1e6b0d485faca622. Official Rust 1.100 installed under .tools; XCFramework compilation in progress. Multilingual config endpoint returned HTTP 401 unauthenticated; user notified and asked to authenticate locally.
Task 2: text tests first failed against stub behavior. Paragraph preservation test exposed newline consumption in heading/list regex; restrict indentation to horizontal whitespace.
Task 1: XCFramework built successfully for all four upstream targets. Multilingual export succeeded after user login: model revision 1537ce46c64f42903e0d608b132ccb073dac46d2, 125 MB initial bundle, English/Spanish confirmed, all exported hashes verified.
Task 2: 15 tests pass (text, cursor/source mapping, language/voice filtering, cancellation/lifecycle, and real silent audio playback).
Task 3: real-player stop test exposed a cross-queue deadlock: AVAudioPlayerNode.stop waits for completion callbacks while callbacks waited on the same held state lock. Stack sample confirmed it. Separate state and control locks fixed the issue; pause/drain/reuse tests pass.
Task 4: native SwiftUI app Debug simulator build succeeded. UI tests in progress.
Ruling: default multilingual checkpoint includes only one voice — fetch compatible public English/Spanish voice embeddings and re-export with --voices to preserve useful selection and comparison.
Ruling: use CPU inference on the simulator, Neural Engine on device — simulator has no Neural Engine.

Final review: one fresh read-only reviewer inspected app/core/player/project/scripts. Four Important findings reproduced before fixes:
- headingHighlightCoversTheWholeOriginalHeading: wrong {2,1} range instead of {2,7}.
- oversizedUnicodeGraphemeAlwaysMakesForwardProgress: isolated process hung past 8 seconds and was terminated.
- stoppingDuringStreamNeverLeavesLateAudioScheduled: observed 128 stale scheduled frames after Stop.
- freshPlaybackReactivatesOutputAfterInterruptedSessionWasStopped: output remained paused/inactive.
Fix pass: map synthesized suffix punctuation to the retained heading end; consume an indivisible oversized grapheme whole; synchronize cancellation checks and enqueue with Stop; reactivate output for every fresh reading/preview session. Regression suite running.
Ruling: an indivisible grapheme may exceed the normal 350 UTF-16-unit passage limit — preserves Unicode and guarantees forward progress instead of splitting a visible character or hanging.
Reviewer deferred hardware-dependent acoustic quality, sustained background execution, interruption/headphone behavior and final build results to validation by the parent/device. Model credentials and Batch/export were deliberately outside review.

Final review fixes: all four Important regressions passed; full suite 21/21 before file-import extraction. Expanded real-file tests exposed Foundation accepting a truncated UTF-16 byte as empty text; require BOM and complete UTF-16 pairs. Full suite now 25/25 passing.
Ruling: UTF-16 imports must carry a BOM and complete code-unit pairs — reject malformed data rather than silently replacing the story with an empty string.
Visual verification: the initial UI bounds assertions were insufficient because accessibility windows could exceed physical display bounds. A screenshot-bounds assertion reproduced the clipped player. Compact content now scrolls, accessibility pickers/actions stack vertically, and the player adapts to large text. Two targeted layout regressions passed after the fix.
Reviewer minor exporter backup-parent issue fixed by creating .build-logs. No deferred code-review issues remain; hardware and Files-provider/VoiceOver integration checks are explicitly listed in VALIDATION.md.

Task 5 complete: final core/player suite 25/25; iPhone UI 5/5; iPad UI 5/5, including actual multilingual synthesis. Debug/Release simulator and unsigned device builds passed. Every built bundle retains the 70-file hashed Models export, minimum iOS18 and background audio declarations. Project regeneration is deterministic. No root Git repository was created or merged; completed app is preserved in the requested folder. Physical-device signing/execution, full VoiceOver and external Files-provider integration remain explicitly unverified in VALIDATION.md.
