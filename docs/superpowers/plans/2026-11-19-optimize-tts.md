# Optimize TTS Implementation Plan

**Goal:** Implement the user-approved on-device optimization and guided external-app fallback.
**Architecture:** ReaderCore owns prompt/result processing, ordered chunk execution, and durable handoff snapshots. An injectable app service uses Foundation Models; ReaderModel owns atomic application and restoration. SwiftUI presents progress, sharing, pasting, and reports.
**Tech stack:** Swift 6, SwiftUI/UIKit, Foundation Models on iOS 26+, existing iOS 18 deployment target.
**Spec:** User-approved plan in this chat, 2026-11-19.

## Constraints and review focus
- Preserve exact source in exported attachments and restoration snapshots.
- Never apply partial, malformed, canceled, or stale optimization results.
- Report text never enters playback; external plain Part A is supported.
- Pending handoff survives termination; later imports require replacement confirmation.
- All input characters survive Unicode-safe chunking; oversized context retries are bounded.

## Tasks
1. Core: add failing tests for prompt, response parsing, exact chunk reconstruction, retries/cancellation and durable snapshots; implement and run swift test.
2. App: implement injectable Foundation Models service and ReaderModel coordination; integrate progress/cancel, handoff, result confirmation, report and restore UI. Bundle prompt through project generator. Add deterministic UI coverage.
3. Validate: run Swift tests, Debug/Release simulator and unsigned device builds, selected UI tests. Review complete diff, fix material issues, document observed checks and physical-device limitations.

## Defaults
Use the existing checkout on a feature branch; no dependency downloads. Persist handoff in Application Support and retain attachment files until next launch. Original snapshots are session-local except pending external handoffs. No automatic sends, app UI scripting, or provider API calls.

## Execution record

- [x] Core processing, persistence, and regressions: 37 Swift tests pass.
- [x] Foundation Models service, reader coordination, sharing/export/paste UI, prompt bundling, and deterministic UI injection implemented.
- [x] Independent review completed; material findings addressed with regressions.
- [x] Debug/Release simulator and unsigned Release iPhone builds pass; 11 iPhone UI tests and four focused iPad UI tests pass, including actual playback of deterministic optimized text.
- [x] Documentation and visual layout checks completed. Physical Apple Intelligence/ChatGPT/Claude checks remain explicitly documented in docs/VALIDATION.md.

Ruling: preserve indivisible sentences and offer the external handoff when they exceed context capacity, rather than violating the prompt's rule against sentence splitting. Original source-boundary whitespace is retained when combining converted chunks. The current checkout remains on codex/optimize-tts; no merge, push, or publishing action is part of this request.
