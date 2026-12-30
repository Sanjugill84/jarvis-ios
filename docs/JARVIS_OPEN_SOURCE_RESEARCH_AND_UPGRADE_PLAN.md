# JARVIS iOS — Open-source Research & Upgrade Ledger

**Research snapshot:** 30 December 2026  
**Audited baseline:** `master` at `9adef4d2201af92d674b614be1a8d63d78d611c7`  
**Working branch:** `research/jarvis-ios-capability-upgrades-2026-12-30`  
**Release status:** research and source upgrades only; no final IPA build or installation performed.

This document is an additive research ledger. It does not replace the existing JARVIS roadmap or on-device AI plan.

## 1. Executive decisions

1. Keep the existing SwiftUI app, llama.cpp/GGUF engine, MCP endpoint, App Intents, scheduler, and bundle identifier.
2. Fix trust boundaries and false configuration states before adding large model runtimes.
3. Keep the current Streamable HTTP client temporarily. Prototype the official Swift MCP SDK separately before migration because the current app targets iOS 17 / Swift tools 6.0.
4. Evaluate voice and retrieval packages behind optional adapters. Do not make the app's minimum OS or IPA size change until a device build and measurements justify it.
5. A user-started long-running task using Apple's `BGContinuedProcessingTask` is a high-priority next feature, but it must be wired to a real progress/status source and tested with cancellation, force-quit, and resource-pressure behavior. It is not a permanent daemon.

## 2. Existing JARVIS baseline — verified in source

The audited app already contains:
- SwiftUI command/chat screens and App Intents.
- Local GGUF inference through the llama.cpp Swift package.
- A custom MCP Streamable HTTP client for the EC2 FastMCP `/mcp` endpoint.
- A dynamic prompt built from MCP tools advertised by the connected server.
- A model capability router, model registry, and remote inference path.
- Conversation memory with offline BM25-style lexical retrieval, a sync queue, and an iOS background task queue.
- Speech framework input and AVSpeechSynthesizer output.
- App Intents for capturing thoughts, starting research, status and resume actions; the research branch adds an on-device memory-search shortcut.

The upgrade goal is to improve these existing layers, not replace them with a different AI chat application. Noema is an additional architectural reference: its package targets iOS 17, but its full project includes a large ExecuTorch dependency graph and upstream llama.cpp device-only XCFramework; its root Apache-2.0 licence does not override bundled third-party licences.

## 3. Open-source source-code comparison

| Project | Source-level capabilities found | Licence checked | JARVIS decision |
|---|---|---|---|
| PocketPal AI | GGUF on-device inference; local Whisper dictation; TTS engines; persona profiles; registered tool/Talent engines; bounded agent loop (5 turns, 4 concurrent calls); run-scoped URL allowlist; nonce-delimited untrusted web content; model benchmarking | MIT | Adopt the bounded tool budget, explicit registry, URL/content trust boundary patterns. Do not port its React Native bridges wholesale. |
| LLMFarm | iOS/macOS llama.cpp app; saved/restored inference context; sampling profiles; Apple Shortcuts; RAG with text chunking, DistilBERT/MiniLM embeddings, similarity metrics and a JSON vector store | MIT | Build a retrieval spike around the existing local conversation store. Compare lexical search/Core Spotlight against a small on-device embedding model before selecting a vector database. |
| FluidAudio | Swift/Core ML audio stack: ASR, VAD, speaker diarization, audio enhancement, TTS; ANE-capable inference; release v0.18.8 notes Paradee-8M v1.3 Hindi voice support | Apache-2.0 | Strong optional voice-engine candidate. Hindi TTS is promising in the Paradee release notes, but not considered verified for JARVIS until we test the exact model, pronunciation, memory footprint and iPhone 17 playback. |
| Noema (Nyxa iOS) | Production iOS local-AI reference: GGUF/MLX/ExecuTorch/Core ML/Foundation Models, local document RAG, model hub/download manager, RAM advisor, adaptive runtime presets, speculative MTP, WhisperKit, Spotlight/Siri and indexing Live Activity | Apache-2.0 root licence; bundled dependencies retain their own licences | Best architecture reference for JARVIS model lifecycle, RAM estimates, document provenance and download resume. Do not copy its heavyweight runtime/dependencies wholesale. |
| Official MCP Swift SDK | Typed client/server, Streamable HTTP, protocol discovery and handshake compatibility, tasks, resources/prompts, OAuth, MCP Apps and a Foundation Models bridge; release notes report 100% conformance for the documented protocol revisions | Licence retained in upstream project; re-check at dependency adoption | Prototype in an isolated target before migration. Do not add it to the current release blindly. |

### Important language-coverage caveat

FluidAudio's release notes for v0.18.8 advertise Paradee-8M v1.3 Hindi voices. That is distinct from assuming every Kokoro Hindi voice pack has a correct Hindi grapheme-to-phoneme frontend. An upstream FluidAudio issue documents that some Kokoro voice tensors existed without a matching language-specific G2P path. Treat Paradee Hindi as a test candidate, not as proof that all FluidAudio/Kokoro paths speak Hindi naturally.

For Hindi/Hinglish speech input, PocketPal's use of multilingual Whisper is a useful lead. The current JARVIS Speech framework recognizer is not a verified Hindi/Hinglish solution. A Whisper-based engine should be benchmarked on actual Hindi-English mixed utterances before becoming the default.

## 4. Deeper Noema source inspection

Noema is useful because it is a shipping iOS Swift app, not just a demo. Its repository root licence is Apache-2.0; its manifest uses Swift tools 5.10 and an iOS 17 deployment target, but it pulls in an embedded llama server and a substantial ExecuTorch dependency set. That package size and toolchain footprint make direct adoption a separate product decision.

Source modules inspected:
- `Noema/ModelRAMAdvisor.swift`: separates model weights, KV cache, recurrent state, compute buffers, vision projector, fixed overhead and safety reserve. It can use a live process-available-memory C bridge and exact llama.cpp estimates when runtime metadata is available. This is much safer than using only GGUF file size.
- `Noema/MemoryPromptBudget.swift`: budgets selected memories by token count instead of blindly appending every retrieved passage.
- `Noema/ModelDownloadManager.swift`: has explicit started/progress/verifying/finished/error states, supports pause/resume, and verifies downloaded assets before installation.
- `Noema/DatasetIndexing.swift` and `Noema/EmbeddingBackend.swift`: separate file/source provenance, chunking, embedding and retrieval; useful for a future local PDF/EPUB/document knowledge base.
- `Noema/NoemaSpotlightIndexing.swift`: debounced title indexing and Core Spotlight search entry points; a privacy-conscious JARVIS adaptation should index conversation titles only, not message bodies.
- `Noema/SpeculativeAutoTune.swift`: adjusts draft/speculative decoding based on device and thermal/runtime context.

JARVIS decisions:
1. Do not copy the full RAM estimator until we can feed it the actual metadata exposed by our bundled llama.cpp build. A heuristic can show “estimate only”, but must not promise a model fits.
2. Keep the safer atomic GGUF import/download path now added; implement resumable downloads only with verified HTTP Range/ETag semantics and a checksummed final file.
3. Add token-budgeted memory context before memory grows further.
4. Treat title-only Core Spotlight indexing as a candidate, opt-in feature; never index personal message bodies by default.
5. Design local document RAG with source IDs, chunk provenance, explicit deletion, file-size limits and prompt-injection boundaries before introducing a vector database.

## 4. Compatibility and integration choices

### MCP SDK

- JARVIS project configuration is iOS 17 / Swift tools 6.0.
- The official MCP SDK 1.0 package currently specifies Swift 6.2.3+ and iOS 18+.
- The 0.12.1 package line supports iOS 16+, but specifies Swift tools 6.1.
- Therefore, neither package is a drop-in dependency under the current manifest without a deliberate toolchain and compatibility check. A separate test target should compare its transport/session behavior against the existing FastMCP server before any migration.
- Potential value after migration: MCP task submission/poll/cancel, better discovery/version negotiation, OAuth, and richer resources/prompts—not merely another way to call `tools/list`.

### Audio

- FluidAudio is a native Swift package with Core ML / ANE-oriented paths and optional models downloaded at runtime. The v0.18.8 release notes list Paradee-8M v1.3 Hindi TTS voices; that does not establish Hindi ASR or guarantee low-latency playback on the standard iPhone 17.
- Its runtime assets, first-run download, offline state, memory peak, and real-time behavior need measurement on the standard iPhone 17, not an M-series Mac benchmark.
- Keep the current Speech framework and AVSpeechSynthesizer as fallback. Only activate an additional engine when its model is present and its capability test succeeds.

### Retrieval / memory

- LLMFarm demonstrates a practical local RAG pipeline: chunk -> embed -> similarity search -> return a small number of relevant passages.
- A smaller first stage for JARVIS is local keyword retrieval over conversations and approved documents. This avoids adding a large embedding model before memory, permissions, source provenance, and deletion behavior are designed.
- Future RAG requirements: file type/size limits, chunk provenance, source IDs, local-only by default, explicit cloud-sync opt-in, deduplication, and the ability to delete a source and every derived chunk.

### Background work

- Apple's `BGContinuedProcessingTask` starts because of a foreground user action; it may continue when the app is backgrounded and reports progress in a system Live Activity.
- The system can terminate work under resource pressure, and force-closing the app cancels running tasks. Background GPU access also requires a specific entitlement.
- JARVIS should first use this for measurable user-started jobs (large sync, model import, document indexing, or a remote task with real server-side progress). Do not label it 24/7 or an invisible always-on assistant.

## 5. Source upgrades made on the research branch

These are code edits on the feature branch only. They are **not yet Xcode-build-verified**.

### Security and trust boundary
- MCP credentials are now keyed by endpoint host instead of one global account. An old unscoped token is migrated only to the known JARVIS EC2 host.
- An Authorization bearer token is only sent to the matching HTTPS host. Cleartext HTTP requests never receive the stored bearer token.
- URL credentials in the MCP endpoint are rejected.
- Model tool calls must name a tool advertised by the connected MCP server. Unknown names are rejected, not executed.
- Automatic execution uses a narrow read-shaped prefix allowlist; action/write tokens take precedence, so a name such as `get_and_delete` still requires approval.
- Required JSON Schema inputs and `additionalProperties: false` are checked before a model-initiated call is dispatched.
- Malformed tool-call JSON is kept visible rather than silently converted into an empty argument dictionary.
- Model-initiated calls are bounded to four per turn. Side-effect tools remain in the existing approval queue.
- Advertised tool arguments are checked for required keys, additionalProperties=false, basic JSON types and enums; approval rechecks the advertised schema before dispatch.
- Returned tool text and retrieved local-memory excerpts are wrapped in nonce-delimited untrusted-data markers and capped before being inserted into the next model prompt. Tool output is evidence, never a new instruction source.

### Inference and model routing
- Remote inference now forwards the provided system prompt.
- A missing/invalid remote endpoint produces an explicit error rather than silently sending traffic to the iPhone's own `127.0.0.1:11434`.
- Historical Kali/EC2 Ollama profiles are no longer presented as configured iPhone-local services.
- NVIDIA NIM profiles are no longer presented as configured in the iOS app merely because a key may exist on Hermes/EC2.
- `preferLocal` now changes model sorting; routing also checks vision, multi-turn, output-token, and known pricing constraints.

### Device data and voice
- Conversation memory, sync queue and background task queue are now stored as AES-GCM authenticated vault files using CryptoKit. Each data purpose receives a separate random 256-bit Keychain key; the purpose string is used as authenticated associated data.
- Vault files are written atomically and receive `completeUntilFirstUserAuthentication` iOS file protection. Keychain keys are `AfterFirstUnlockThisDeviceOnly`, allowing eligible background reads after the first unlock but not migration to another device.
- Existing plaintext JSON is migrated by writing and decrypting/verifying the vault before deleting the source. If a vault cannot be opened, the app blocks overwrites and preserves the unreadable ciphertext and legacy source.
- Decryption is fail-closed: a missing vault key never triggers creation of a replacement key. This prevents silently sealing an inaccessible dataset with the wrong key.
- **Signing-team caveat:** Keychain access is tied to the app's signing access group/development team. Keep the same signing team for normal updates; before changing teams, build and test a deliberate data/key export-and-restore path. Do not assume a re-signed IPA can read existing vault keys.
- A lightweight BM25-style local-memory search now retrieves up to three relevant snippets for the latest user query, including Unicode letters and Devanagari combining marks, without an embedding download. When the system exposes a same-language `NLEmbedding` sentence model, JARVIS reranks at most 12–30 top BM25 candidates; if the API returns nil, BM25 remains the fallback. The single embedding instance is used on the MemoryManager MainActor because Apple warns it is not safe for concurrent calls.
- Do not claim Hindi sentence-embedding support from this code yet: Apple's docs explicitly list Hindi for `NLContextualEmbedding`, a different contextual API, not for every `NLEmbedding` sentence model. A nil Hindi sentence model falls back to BM25. Contextual Hindi embeddings remain a future on-device benchmark candidate.
- Retrieved memory is attached only to local inference by default. Remote providers receive no prior-memory excerpts unless the user explicitly enables `Share memory with remote AI providers` in Settings. Results are marked as untrusted historical evidence.
- A new Siri/Shortcuts App Intent, `SearchJARVISMemoryIntent`, returns up to three locally ranked past-conversation excerpts without contacting the backend.
- Voice settings now include on-device-only speech recognition (enabled by default), with an explicit unavailable-locale error rather than silent cloud fallback. TTS chooses `hi-IN` for Devanagari text and `en-IN` otherwise, then uses device-language fallbacks; actual installed voice support must be tested.
- Speech recognition now prefers on-device recognition when the selected system recognizer says it supports it.
- TTS selects the device's preferred language before falling back to en-US, and playback completion/cancellation updates the UI state. This does not yet guarantee a Hindi voice is installed.

## 7. What is deliberately not integrated yet

| Candidate | Why it is deferred | Required proof before adoption |
|---|---|---|
| MCP Swift SDK 1.0 | Swift 6.2.3 / iOS 18 minimum differs from current app target; additional dependency stack | Isolated client against the current FastMCP server, supported protocol negotiation, iOS 17 compatibility decision |
| MCP Swift SDK 0.12.1 | iOS 16+, but Swift tools 6.1 and older protocol feature surface | Xcode toolchain proof and direct comparison with custom client |
| FluidAudio | Audio runtime/assets and binary impact have not been measured on iPhone 17 | Clean Xcode build, first-run download, offline test, memory/thermal/latency benchmark |
| WhisperKit / Whisper.cpp adapter | Need choose the best fit with existing llama.cpp packaging and no duplicate ASR engines | Hindi/Hinglish test corpus, model size, install/download, energy and latency |
| Contextual Hindi embeddings / vector index | Static NLEmbedding rerank is optional and may be unavailable for Hindi; NLContextualEmbedding supports Indic languages but has a separate asset/runtime path | Compare BM25, static NLEmbedding and NLContextualEmbedding on a Hindi/Hinglish query set; measure precision@k, on-device asset availability, latency, memory and battery before indexing vectors |
| BGContinuedProcessingTask | No end-to-end progress/cancel contract yet | Start only from a user action; report accurate progress; handle expiry, cancellation and force-quit |

## 8. Release-gate checklist (before any final IPA build)

1. Re-fetch branch head and review the complete diff against the audited baseline.
2. Run XcodeGen and a clean unsigned **physical iOS device** build. The pinned llama.swift/llama.cpp XCFramework includes macOS and iOS-device slices only; its own README explicitly says iOS Simulator is unsupported, so simulator compile is not a valid release gate for this dependency.
3. Run tool parser tests: valid JSON, malformed JSON, missing required input, unknown tool, read-only name, deceptive mixed name, and >4 tool calls.
4. Verify a token for server A is never sent to server B; verify no bearer token is sent over HTTP; verify the legacy token migrates only to the canonical JARVIS host.
5. Test that remote prompts include the system prompt, and missing endpoint configuration cannot hit iPhone localhost.
6. Verify legacy conversation/sync/task JSON migrates to the AES-GCM vault, read-back succeeds, and legacy plaintext is deleted only after successful authentication/decode.
7. Simulate missing Keychain key, invalid ciphertext, wrong purpose and interrupted migration; confirm the app fails closed, leaves the original vault untouched, and never overwrites it with an empty cache.
8. Install a same-team update over the existing app and confirm existing vault keys remain readable. Do not test a different signing team without a validated export/restore plan.
7. Physical iPhone 17 tests: local model load/inference, MCP connection over Tailscale, disconnect/reconnect, speech input with on-device availability, TTS voice availability, background tasks and memory pressure.
8. Confirm the actual EC2 MCP tool names/schema match the app assumptions before enabling automatic sync or research missions.
9. Produce an unsigned IPA, inspect payload/bundle ID/Info.plist/architectures, then choose a signing path. Back up JARVIS user data before any re-sign/install that changes the signing team.

## 9. Research links

- PocketPal source and feature descriptions: https://github.com/a-ghorbani/pocketpal-ai
- PocketPal agent runner: https://github.com/a-ghorbani/pocketpal-ai/blob/main/src/services/agent/AgentRunner.ts
- PocketPal untrusted web content wrapper: https://github.com/a-ghorbani/pocketpal-ai/blob/main/src/services/talents/untrustedContent.ts
- PocketPal URL allowlist: https://github.com/a-ghorbani/pocketpal-ai/blob/main/src/services/talents/readUrlAllowlist.ts
- LLMFarm source and README: https://github.com/guinmoon/LLMFarm
- LLMFarm RAG prototype: https://github.com/guinmoon/LLMFarm/blob/main/LLMFarm/RAG/RAG.swift
- Noema iOS source and README: https://github.com/nyxusmakes/nyxa-ios
- Noema RAM advisor: https://github.com/nyxusmakes/nyxa-ios/blob/main/Noema/ModelRAMAdvisor.swift
- Noema download manager: https://github.com/nyxusmakes/nyxa-ios/blob/main/Noema/ModelDownloadManager.swift
- Noema local document indexing: https://github.com/nyxusmakes/nyxa-ios/blob/main/Noema/DatasetIndexing.swift
- Noema Spotlight integration: https://github.com/nyxusmakes/nyxa-ios/blob/main/Noema/NoemaSpotlightIndexing.swift
- Noema memory prompt budgeting: https://github.com/nyxusmakes/nyxa-ios/blob/main/Noema/MemoryPromptBudget.swift
- FluidAudio source: https://github.com/FluidInference/FluidAudio
- FluidAudio v0.18.8 release: https://github.com/FluidInference/FluidAudio/releases
- FluidAudio Kokoro language/G2P issue: https://github.com/FluidInference/FluidAudio/issues/926
- Official MCP Swift SDK: https://github.com/modelcontextprotocol/swift-sdk
- MCP SDK 0.12.1 manifest: https://github.com/modelcontextprotocol/swift-sdk/blob/0.12.1/Package.swift
- MCP SDK 1.0 manifest: https://github.com/modelcontextprotocol/swift-sdk/blob/1.0.0/Package.swift
- Apple continued background tasks: https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados
- Apple continued task class: https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask
- Apple continued task request: https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest

---
**Build policy for this branch:** no release IPA workflow is run from this branch. A separate `validate-ios-sources.yml` workflow compiles for physical iOS and simulator targets only; it does not archive, package, sign, or upload an IPA. The existing master release workflow is separate.


## 8. Additional evidence from the second source-level pass (2026-12-30)

### On-device GGUF memory estimates (PocketPal fixtures)

PocketPal publishes GGUF header fixtures and llama.cpp memory-breakdown captures made with its vendored llama.rn/llama.cpp CPU backend on an aarch64 host. These are **reference estimates, not measurements from Sanju's iPhone 17**. The capture used one inference sequence, f16 KV, and a context-specific allocation; Metal/GPU allocations, the iOS OS footprint, foreground apps, and runtime pressure can change physical-device results.

| Model / quantization | File size | llama.cpp total at 4K context |
|---|---:|---:|
| Qwen3.5-2B Q4_0 | 1.21 GB | 1.82 GB |
| Qwen3.5-4B Q4_0 | 2.58 GB | 3.31 GB |
| Gemma-4-E4B-it Q4_0 (GGUF metadata labels 7.5B) | 4.84 GB | 5.55 GB |

Implication: retain a 2B–4B device tier as the practical default range and treat 7.5B–9B as an opt-in experiment that must pass physical iPhone peak-memory, 4K/8K context, thermal and repeated-turn tests. Never equate a GGUF file size with required runtime RAM. PocketPal fixture sources: `jest/fixtures/gguf-memory/README.md`, `file-sizes.tsv`, and the model-specific `buffers/*.txt`.

PocketPal's iPhone 17 Pro *simulator* TTS baseline reports active peak process footprints of roughly 270 MB (Kitten), 453 MB (Supertonic), and 626 MB (Kokoro). Those numbers are not a physical iPhone 17 benchmark and should only inform candidate selection; JARVIS still needs direct on-device profiling.

### Newly verified multilingual TTS candidate

FluidAudio v0.18.8 release notes confirm Paradee-8M v1.3 with eight voices, including Hindi (`hf_alpha`, `hm_omega`), French and Spanish; upstream reports one 8.5 MB int8 ONNX model and about 62× real-time on a single CPU thread. FluidAudio wraps/downloads separate voice/G2P resources. This is promising for an optional Hindi voice engine, but it is **not integrated yet**: validate package binary size, first-run model download, Core ML/CPU path and A19 thermal/voice quality before adding it. Kokoro's Hindi phoneme frontend has a separate G2P limitation; do not conflate Kokoro Hindi voice timbre with full Hindi phoneme support.

### Latest Swift/toolchain and SDK gate

- Official MCP Swift SDK 1.0 is Tier 1 and passes its conformance suite, but its package manifest requires Swift 6.2.3 / Xcode 26.2+ and iOS 18+. JARVIS remains Swift 6.0 / iOS 17, so retain the existing Streamable HTTP client until the target/toolchain upgrade is deliberate.
- Argmax Open Source SDK (`WhisperKit`, `SpeakerKit`, `TTSKit`) is an alternative optional on-device voice stack. Verify the exact release, license and model download size before adoption.
- SQLite Vector is Apache-2.0, but its Swift package manifest requires Swift tools 6.1 even though its Apple binary lists iOS 12. It remains deferred while JARVIS targets Swift tools 6.0.



### Latest validation result (2026-12-30)

- Source head before the validation-only cleanup: `81ea9d9520390f77ff8d8f26cd17d20fb1b42c3f`.
- The unsigned physical iOS device target compiled successfully in GitHub Actions.
- The simulator target failed because the pinned llama.swift package README states its XCFramework contains only `macos-arm64_x86_64` and `ios-arm64` slices and does not support iOS Simulator. The validation workflow now checks the device target only and prints this known simulator limitation; it does not pretend the simulator passed.
- No IPA archive, IPA packaging, signing, upload or installation was run from this research branch.
- A subsequent device-only validation run is required after the workflow/source warning cleanup commits.
