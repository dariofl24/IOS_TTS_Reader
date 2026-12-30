# My TTS Reader

Native SwiftUI Reader for **iOS 18+**, supporting iPhone and iPad. Speech runs entirely on the device using Gradium Phonon and Core ML. Ordinary speech needs no Ollama server, network connection, account, or runtime model download. Optional text optimization uses Apple Intelligence on supported devices and bundled local English/Spanish rules elsewhere.

This checkout already contains the built XCFramework and exported multilingual Models folder.

## Run on an iOS simulator

Xcode 27 shows simulators in **Device Hub**. [Apple’s guide to running apps on simulated devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)

1. Open `PhononReader.xcodeproj` in Xcode on an Apple-silicon Mac.
2. Select the **PhononReader** scheme and choose **iPhone 13** (or another iOS simulator) from the run destination menu.
3. Choose **Product > Run** (⌘R). Xcode builds and launches the app, then opens the simulator in a compact Device Hub window.

If the iOS runtime is missing, install it in **Xcode > Settings > Components**. If the runtime is installed but your device is missing, choose **Manage Devices…** from the run destination menu and use **Add Device** in Device Hub to create it. [Apple’s Device Hub guide](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub/)

### Run from Terminal

From the repository root, list available simulators and copy the UUID of the device you want.

```sh
xcrun simctl list devices available
```

Replace `PASTE_SIMULATOR_UUID_HERE` with the UUID you copied, then run the block.

```sh
SIMULATOR_ID='PASTE_SIMULATOR_UUID_HERE'
xcodebuild -project PhononReader.xcodeproj -scheme PhononReader \
  -configuration Debug -destination "id=$SIMULATOR_ID" \
  -derivedDataPath DerivedData build &&
xcrun simctl bootstatus "$SIMULATOR_ID" -b &&
xcrun simctl install "$SIMULATOR_ID" \
  DerivedData/Build/Products/Debug-iphonesimulator/PhononReader.app &&
xcrun simctl launch "$SIMULATOR_ID" com.darioflores.PhononReader
```

To see the app after launching with `simctl`, choose **Xcode > Open Developer Tool > Device Hub** and select the booted simulator. Click **Switch to compact window** for a standalone device window.

To run on a physical iPhone, select your development team in **Signing & Capabilities**.

## Reader features

- Paste or edit text, use **☰ → Clear Text**, or choose **☰ → Open File** to import `.txt`, `.md`, and `.markdown` from Files. File drop is supported on iPad.
- English and Spanish speech, with 62 bundled catalog voices. Zoey and Noa are the defaults when available.
- Read from the text cursor, or use From Start. Speech normalization removes Markdown and normalizes punctuation; the editor retains the original text.
- Pause, resume, stop, passage highlights and progress driven by actual audio playback.
- Tap the compact language and voice row or choose **☰ → Voice Settings** to change language, choose a voice, or preview it. The editor stays expanded during playback and while paused.
- Use **☰ → Preview Voice** for a quick sample or **☰ → Compare Voices** to try different voices with up to 500 characters of custom text.
- With AirPods Pro connected, start reading in the app. Press either stem once to pause and again to resume at the same spot, even with the screen locked. iOS decides which app receives the gesture.
- Background audio, lock-screen play/pause/stop, interruption handling and headphone-disconnect pausing. Resume is always explicit after an interruption.
- Light/dark appearance, Dynamic Type and accessibility labels.

The Batch page, audio-file generation, WAV export and downloads are deliberately excluded.

## Save and reopen text

Open **☰** in the upper left and choose **Save** to name a text on this device. Use **Save** again after editing or **Save As…** to create an independent copy. Choose **☰ → Library** to reopen a text, or use its **…** menu to rename or delete it. Clearing the editor leaves saved copies intact.

Choose **New Folder** in the Library or when saving. Each text can belong to one folder or stay **Unfiled**. **Save As…** starts in the current folder. Use a text’s **… → Move to Folder** to change its location. Open **All Texts** to browse across folders. The folder’s **…** menu lets you rename or delete it. Deleting a folder returns its texts to Unfiled.

Saving during optimization preserves the input immediately once you confirm its name. When processing finishes, the active saved entry opens with the optimized text, **Restore Original**, and any report. If you cancel or close the app before completion, reopen the saved input to try again. Save edits explicitly before closing the app.

## Optimize TTS

Choose **☰ → Optimize TTS** to prepare text using the bundled `tts_enhance.md` prompt. On supported iOS 26+ devices with Apple Intelligence enabled and its model ready, preparation runs on-device. Review the converted text, then tap Play. After optimization, the menu offers **Restore Original** to recover the source and **View Report** to review the model’s flags. Editing clears an outdated report.

Long documents are processed in order with fresh model sessions and context budgeting. Sentence boundaries are preserved. If the Apple model cannot complete the request (including an oversized sentence or an incorrectly formatted answer), the app automatically prepares the entire original text using the local rules instead. The report identifies this fallback. The model can still make editorial mistakes, so review its output.

When Apple Intelligence is unavailable (including iOS 18 devices), **Optimize TTS** automatically runs bundled local preparation scripts using the selected English/Spanish language. These are the same rule engine and default pronunciation dictionary from `ollama_tts` commit `bca9b63`, run through Apple's JavaScriptCore. They convert supported numbers, dates/times, titles, acronyms, punctuation, and known pronunciations without a server, network connection, Python, Node, or language-model download. **View Report** lists unconverted items to review; rule-based preparation does not perform all semantic checks in the LLM prompt. Prepared output bypasses ordinary Markdown cleanup during playback; editing or restoring returns to the ordinary cleanup path.

The reference scripts and pronunciation dictionary are bundled snapshots; edits to the web app's pronunciation list do not automatically update this copy. Source provenance is in `Sources/ReaderCore/Resources/TTSOptimizer/PROVENANCE.md`.

Optimization stays entirely on-device. Text saved by older versions is recovered as an ordinary document.

## Build the two Phonon pieces from source

The authoritative upstream instructions are [Vendor/xn-ptts/ios/PhononTTS/README.md](Vendor/xn-ptts/ios/PhononTTS/README.md). This app uses that directory as a **local Swift package**, links its `ptts` product and imports `PhononTTS`. It does not use the repository-root release package.

Upstream source revision: `ce2b35c09206596365d12eac1e6b0d485faca622`.

Rust is installed locally under `.tools`. The scripts use it without modifying your shell startup files. If restoring this project without `.tools`, install Rust using [rustup](https://rustup.rs) or repeat the workspace-local installation:

```sh
mkdir -p .tools
curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o .tools/rustup-init.sh
CARGO_HOME="$PWD/.tools/cargo" RUSTUP_HOME="$PWD/.tools/rustup" \
  sh .tools/rustup-init.sh -y --profile minimal --no-modify-path
```

If restoring without the upstream checkout:

```sh
git clone https://github.com/gradium-ai/xn-ptts.git Vendor/xn-ptts
git -C Vendor/xn-ptts checkout ce2b35c09206596365d12eac1e6b0d485faca622
git -C Vendor/xn-ptts apply "$PWD/docs/phonon-player.patch"
```

Build the compiled core:

```sh
./scripts/build-phonon.sh
```

This invokes upstream `./ios/build-xcframework.sh` and builds arm64 iPhone, simulator, Mac and Catalyst libraries. All app configurations exclude `x86_64`.

Accept the [multilingual model terms](https://huggingface.co/gradium/phonon-40m-multilingual), then authenticate using `hf auth login` in your terminal. Authentication is needed for export only. Never place a token in the app or project files.

```sh
./scripts/export-models.sh
```

This downloads the pinned English/Spanish catalog embeddings, runs the `export_coreml` example with the pinned multilingual checkpoint and `--voices`, verifies exported sizes and SHA-256 hashes, and replaces `Models` only after a complete export. Existing models are retained under `.build-logs` as a backup. It also regenerates the bundled voice metadata.

The equivalent exporter invocation, from the Phonon checkout after sourcing `scripts/environment.sh`, is:

```sh
cargo run --release -p ptts --example export_coreml --features hub -- \
  --model hf://gradium/phonon-40m-multilingual@1537ce46c64f42903e0d608b132ccb073dac46d2 \
  --voices /path/to/ios_codex/.voice-input /path/to/export/Models
```

`Models` is a **PBXFileReference with file type `folder`** in Copy Bundle Resources. It is not an Xcode synchronized folder or a group of model resources. Do not replace this with automatically compiled Core ML model build inputs: the built app must retain one Models folder with `.mlpackage` files inside. Installation copies it to writable Application Support before loading; first load compiles it there. The model bundle is approximately 134 MiB before installed/compiled copies.

`python3 scripts/generate-project.py` deterministically recreates the checked-in Xcode project and shared scheme if sources/resources are added. It requires no XcodeGen installation.

## Verify

```sh
swift test
xcodebuild -project PhononReader.xcodeproj -scheme PhononReader \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project PhononReader.xcodeproj -scheme PhononReader \
  -configuration Release -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project PhononReader.xcodeproj -scheme PhononReader \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
```

For UI tests, use the shared scheme and an available arm64 simulator:

```sh
xcodebuild -project PhononReader.xcodeproj -scheme PhononReader \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath DerivedData -parallel-testing-enabled NO test
```

The UI suite uses real bundled models for English/Spanish playback and tests editor/voice-comparison behavior. A separate Debug-only launch argument exercises missing-model recovery without altering resources. The first real load can take substantially longer than subsequent launches. The simulator uses Phonon's CPU compute mode; an iPhone uses the Neural Engine.

Inspect bundled resources after each build:

```sh
python3 scripts/verify-models.py DerivedData/Build/Products/Debug-iphonesimulator/PhononReader.app/Models
```

See [docs/VALIDATION.md](docs/VALIDATION.md) for observed test results and remaining physical-device checks.

## Implementation

`ReaderCore` contains source-mapped text normalization, voice metadata and the tested playback controller. `PhononReader` contains the SwiftUI interface, wrapped UIKit text editor and Phonon/audio-session integration. The long-lived app model retains both Phonon and PhononPlayer. Stop cancels the playback task and clears scheduled audio; a new session awaits the previous task before configuring the same model/player.

Each passage streams through `player.play(tts.stream(text))`, followed by audio draining. Generation is bounded to a single passage (maximum 350 UTF-16 units), avoiding whole-document audio caching. Passage pauses match the web Reader: 50 ms within a paragraph, 250 ms at paragraph ends. Editing/replacing text or changing language/voice stops the current reading or preview.

The local PhononPlayer extension adds pause/resume, played/scheduled frame counts, and cancellable draining. It retains upstream streaming behavior: `play` ends when generation finishes, while `waitUntilDrained` waits for output. Frame accounting uses `.dataPlayedBack` callbacks rather than generated audio length. Separate audio-control and callback-state locks avoid a stop/callback deadlock. The patch is recorded at [docs/phonon-player.patch](docs/phonon-player.patch).

## Licensing

Phonon runtime code is MIT or Apache-2.0; see the upstream checkout's license files. The multilingual model weights use **CC BY-NC 4.0**, separate from the code license. The model is intended here for personal/noncommercial use; the login/access flow does not grant commercial rights. Model and voice source revisions and catalog attribution are recorded under `docs`. Consult Gradium's model and voice repository terms before distributing the app or its bundled assets.
