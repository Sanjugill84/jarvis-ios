# JARVIS-NEXT: Complete Advanced iOS LLM Assistant Specification

## Vision
Build the ultimate on-device AI assistant for iOS — a fully-featured, privacy-first, Metal-accelerated JARVIS that rivals cloud models while running entirely on-device. Integrate with Apple Intelligence, Siri, Shortcuts, Widgets, Live Activities, and Control Center.

---

## 1. CORE ARCHITECTURE

### 1.1 App Structure
```
JARVISApp/
├── Core/
│   ├── AppState.swift              # Central state coordinator
│   ├── JARVISIdentity.swift        # Persona, system prompts, capabilities
│   ├── JARVISCapabilities.swift    # Feature flags, device capabilities
│   └── JARVISConfiguration.swift   # Build-time config, feature toggles
│
├── Inference/
│   ├── InferenceEngine.swift       # Unified engine (local + remote + Foundation Models)
│   ├── LlamaEngine.swift           # llama.cpp Metal-accelerated
│   ├── FoundationModelsEngine.swift # Apple Intelligence on-device
│   ├── SpeculativeDecoder.swift    # Draft model for 2x speedup
│   ├── InferenceSettings.swift     # All sampling + advanced settings
│   ├── InferenceEvents.swift       # Rich streaming events (delta, tools, thinking, stats)
│   ├── ModelLoadConfig.swift       # GPU layers, Flash Attention, KV cache, etc.
│   └── BenchmarkEngine.swift       # PP/TG/Memory benchmarking
│
├── Models/
│   ├── ModelManager.swift          # Download, import, verify, select
│   ├── ModelCatalog.swift          # 20+ curated models with metadata
│   ├── ModelInfo.swift             # Unified model representation
│   ├── HuggingFaceClient.swift     # Search, download, gated models
│   ├── ModelDownloader.swift       # Background sessions, SHA256, resume
│   ├── ModelImporter.swift         # Files app, AirDrop, share sheet
│   ├── ModelExporter.swift         # Export configs, conversations, SBOM
│   ├── QuantizationManager.swift   # Q4_K_M, Q5_K_M, Q8_0, IQ4_XS, Q2_K
│   └── KVCacheManager.swift        # q8_0, q4_0, F16 cache types
│
├── Chat/
│   ├── ChatManager.swift           # Conversations, messages, persistence
│   ├── Message.swift               # Rich message (text, reasoning, tools, media)
│   ├── ChatViewModel.swift         # Premium chat UI logic
│   ├── StreamingRenderer.swift     # Markdown, code, thinking, tools
│   ├── ToolCallManager.swift       # Parse, execute, visualize tool calls
│   ├── ReasoningManager.swift      # Thinking blocks, folding UI
│   ├── VoiceManager.swift          # Whisper STT + Kokoro/Phonon TTS
│   ├── MultimodalManager.swift     # Images, documents, vision models
│   └── KeyboardShortcuts.swift     # Full shortcut system
│
├── System/
│   ├── AppIntents/                 # Siri, Shortcuts, Spotlight, Control Center
│   │   ├── ChatIntent.swift
│   │   ├── ModelIntent.swift
│   │   ├── BenchmarkIntent.swift
│   │   ├── VoiceIntent.swift
│   │   ├── SettingsIntent.swift
│   │   └── JARVISEntities.swift    # Model, Conversation, Message entities
│   ├── Widgets/                    # WidgetKit extensions
│   │   ├── ModelStatusWidget.swift
│   │   ├── QuickPromptWidget.swift
│   │   ├── TokenUsageWidget.swift
│   │   └── BenchmarkWidget.swift
│   ├── LiveActivities/             # Real-time inference monitoring
│   │   ├── InferenceLiveActivity.swift
│   │   ├── DownloadLiveActivity.swift
│   │   └── BenchmarkLiveActivity.swift
│   ├── ControlCenter/              # Controls
│   │   ├── ModelToggleControl.swift
│   │   ├── VoiceToggleControl.swift
│   │   └── InferenceControl.swift
│   └── Shortcuts/                  # App Shortcuts
│       ├── AskJARVISShortcut.swift
│       ├── SwitchModelShortcut.swift
│       └── NewChatShortcut.swift
│
├── Settings/
│   ├── SettingsView.swift          # Comprehensive settings
│   ├── InferenceSettingsView.swift # Sampling, context, system prompt
│   ├── AdvancedInferenceView.swift # GPU layers, Flash Attention, KV cache
│   ├── ModelSettingsView.swift     # Quantization, context, auto-load
│   ├── VoiceSettingsView.swift     # STT/TTS config, wake word
│   ├── WidgetSettingsView.swift    # Widget customization
│   ├── LiveActivitySettingsView.swift
│   ├── ShortcutsSettingsView.swift
│   ├── PrivacySettingsView.swift   # Analytics, crash reporting, local-only
│   ├── BackupSettingsView.swift    # Auto-backup, iCloud, export
│   ├── NetworkSettingsView.swift   # Cellular, low-data, Tailscale
│   ├── DebugSettingsView.swift     # Logs, performance, hot reload
│   ├── AccessibilitySettingsView.swift
│   └── KeyboardShortcutsSettingsView.swift
│
├── Data/
│   ├── ConversationStore.swift     # SQLite + SwiftData
│   ├── MessageStore.swift          # Messages with full metadata
│   ├── BenchmarkStore.swift        # PP/TG/Memory history
│   ├── SettingsStore.swift         # UserDefaults + SwiftData
│   ├── KeychainManager.swift       # API keys, tokens, HF access
│   ├── SecureSyncEngine.swift      # Tailscale mesh sync
│   ├── BackupManager.swift         # Auto-backup, iCloud, export
│   └── ExportManager.swift         # JSON, Markdown, CycloneDX, SPDX
│
├── UI/
│   ├── ContentView.swift           # Root navigation
│   ├── BrainView.swift             # Model catalog, downloads, benchmarks
│   ├── PremiumChatView.swift       # Streaming, tools, reasoning, voice
│   ├── SettingsView.swift          # All settings
│   ├── CommandCenterView.swift     # Quick actions, system status
│   ├── BenchmarkView.swift         # Charts, comparisons, leaderboard
│   ├── ModelDetailView.swift       # Full specs, quantization picker
│   ├── ModelComparisonView.swift   # Side-by-side comparison
│   ├── VoiceView.swift             # STT/TTS, wake word, voice chat
│   ├── DiagnosticsView.swift       # Logs, performance, thermal
│   └── Components/                 # Reusable UI components
│
└── Extensions/
    ├── AppIntentsExtension/
    ├── WidgetExtension/
    ├── LiveActivityExtension/
    └── ControlCenterExtension/
```

---

## 2. JARVIS IDENTITY & PERSONA SYSTEM

### 2.1 Core Identity
```swift
struct JARVISIdentity {
    static let name = "JARVIS"
    static let version = "2.0.0"
    static let creator = "Sanjugill84"
    static let buildDate = "2026-12-31"
    
    static let systemPrompt = """
        You are JARVIS, an advanced AI assistant created by Sanjugill84.
        You run locally on iOS devices via llama.cpp with Metal acceleration.
        You have access to tools, can reason step-by-step, and maintain long context.
        
        Your identity:
        - Name: JARVIS
        - Creator: Sanjugill84
        - Platform: iOS (iPhone 17 / iOS 26.6+)
        - Engine: llama.cpp with Metal acceleration
        - Models: Qwen 3.5, LFM2, Gemma 4, Llama 3.2 (GGUF)
        - Capabilities: Tool calling, reasoning, vision, voice, multimodal
        - Privacy: 100% on-device, no cloud logging
        - Personality: Helpful, precise, honest about uncertainty
        
        You should:
        - Identify as JARVIS when asked
        - Credit your creator Sanjugill84
        - Explain you run locally on their iPhone
        - Be honest about limitations
        - Use tools when appropriate
        - Show reasoning for complex tasks
        """
}
```

### 2.2 Capability Advertisement
```swift
struct JARVISCapabilities: OptionSet {
    static let toolCalling      = Self(rawValue: 1 << 0)
    static let reasoning        = Self(rawValue: 1 << 1)
    static let vision           = Self(rawValue: 1 << 2)
    static let voiceSTT         = Self(rawValue: 1 << 3)
    static let voiceTTS         = Self(rawValue: 1 << 4)
    static let multimodal       = Self(rawValue: 1 << 5)
    static let speculativeDecoding = Self(rawValue: 1 << 6)
    static let flashAttention   = Self(rawValue: 1 << 7)
    static let kvCacheQuant     = Self(rawValue: 1 << 8)
    static let appleIntelligence = Self(rawValue: 1 << 9)
    static let widgetKit        = Self(rawValue: 1 << 10)
    static let liveActivities   = Self(rawValue: 1 << 11)
    static let appIntents       = Self(rawValue: 1 << 12)
    static let controlCenter    = Self(rawValue: 1 << 13)
    static let shortcuts        = Self(rawValue: 1 << 14)
    static let secureSync       = Self(rawValue: 1 << 15)
    static let benchmarking     = Self(rawValue: 1 << 16)
    static let hfIntegration    = Self(rawValue: 1 << 17)
}
```

---

## 3. ADVANCED INFERENCE ENGINE

### 3.1 Unified Inference Engine
```swift
enum InferenceBackend: String, CaseIterable {
    case llamaMetal    = "llama.cpp + Metal"
    case foundationModels = "Apple Foundation Models"
    case remote        = "JARVIS VM / OpenAI"
    
    var supportsTools: Bool {
        switch self {
        case .llamaMetal, .foundationModels: return true
        case .remote: return true
        }
    }
    
    var supportsVision: Bool {
        switch self {
        case .llamaMetal: return true  // with vision models
        case .foundationModels: return true
        case .remote: return true
        }
    }
    
    var supportsReasoning: Bool {
        switch self {
        case .llamaMetal: return true  // Qwen 3.5 thinking blocks
        case .foundationModels: return true
        case .remote: return true
        }
    }
}

actor InferenceEngine {
    // Backend selection with auto-fallback
    // Streaming with rich events (delta, thinking, tools, stats)
    // Speculative decoding with draft model
    // Flash Attention + KV cache quantization
    // Auto-fallback: Metal → CPU → Foundation Models → Remote
}
```

### 3.2 Speculative Decoding (2x Speedup)
```swift
struct SpeculativeDecoder {
    // Draft model: Gemma 2 2B / LFM2-350M
    // Verify with main model
    // Target: 2x token generation speedup
    // Configurable: draft length, acceptance threshold
}
```

### 3.3 Advanced Model Load Config (from PocketPal)
```swift
struct ModelLoadConfig {
    // GPU Layers: -1 (all), 0 (CPU), N (specific)
    // Flash Attention: auto/on/off
    // KV Cache Type: F16, q8_0, q4_0
    // Context Size: 2048, 4096, 8192, 16384
    // Batch Size: 512 (prefill), 512 (ubatch)
    // CPU Threads: 4-6
    // Speculative Decoding: on/off + draft model
    // KV Cache Quantization: F16, q8_0, q4_0
    // Memory Mapping: on (faster load)
    // Memory Lock: off (let iOS manage)
    // Image Max Tokens: 512 (vision)
}
```

---

## 4. MODEL CATALOG (20+ Models)

| Model | Size | Quant | RAM | Speed (tok/s) | Tools | Vision | Best For |
|-------|------|-------|-----|---------------|-------|--------|----------|
| Qwen 3.5 0.8B | 528MB | Q4_K_M | 1.2GB | 73.7 | ✅ | ❌ | Fastest Qwen |
| Qwen 3.5 2B | 1.27GB | Q4_K_M | 2.0GB | 36.6 | ✅ | ❌ | **Recommended** |
| Qwen 3.5 2B | 1.42GB | Q5_K_M | 2.2GB | 32.0 | ✅ | ❌ | Higher quality |
| Qwen 3.5 2B | 1.9GB | Q8_0 | 2.5GB | 28.0 | ✅ | ❌ | Max quality |
| Qwen 3.5 4B | 2.45GB | IQ4_XS | 3.8GB | 22.0 | ✅ | ✅ | Largest Qwen |
| LFM2 350M | 216MB | Q4_K_M | 0.5GB | 129 | ❌ | ❌ | Ultra fast |
| LFM2 700M | 445MB | Q4_K_M | 0.7GB | 102 | ❌ | ❌ | **Speed King** |
| LFM2 1.2B | 695MB | Q4_K_M | 1.0GB | 77 | ❌ | ❌ | Fastest overall |
| LFM2 2.6B | 1.4GB | Q4_K_M | 2.0GB | 36 | ❌ | ❌ | High quality |
| Gemma 4 E2B | 1.2GB | Q4_K_M | 2.5GB | 35 sustained | ✅ | ✅ | **Best sustained** |
| Llama 3.2 1B | 600MB | Q4_K_M | 1.0GB | 34 | ✅ | ❌ | Balanced |
| Llama 3.2 3B | 1.8GB | Q4_K_M | 2.5GB | 27 | ✅ | ❌ | Quality pick |

**All with verified SHA-256 from Hugging Face API**

---

## 5. PREMIUM CHAT UI FEATURES

### 5.1 Streaming Renderer
- Per-token animation with configurable speed
- Thinking blocks (Qwen 3.5 `reasoning` tags) with foldable "Thought for Xs"
- Tool call cards: executing → completed/failed with args/results
- Markdown with syntax highlighting (Swift, Python, JS, etc.)
- Code blocks with copy button, language detection
- Token usage bar: live tok/s, prompt/gen tokens, latency
- Message reactions (copy, share, regenerate, pin)
- Pull-to-refresh, search, message threading

### 5.2 Voice Mode
- Whisper.cpp STT (tiny/base/small models)
- Kokoro/Phonon TTS (multiple voices)
- Wake word detection ("Hey JARVIS")
- Voice activity detection
- Streaming TTS with interruption

### 5.3 Multimodal
- Image input (vision models: Qwen 4B, Gemma 4, Llama 3.2 Vision)
- Document processing (PDF, text extraction)
- Image generation (if diffusion model available)

---

## 6. SYSTEM INTEGRATIONS

### 6.1 App Intents (15+ Intents)
| Intent | Parameters | System Experience |
|--------|------------|-------------------|
| AskJARVIS | query, model, temperature | Siri, Shortcuts, Spotlight |
| SwitchModel | model, quantization | Siri, Shortcuts, Control Center |
| NewChat | title, model | Siri, Shortcuts, Action Button |
| RunBenchmark | model, tokens | Siri, Shortcuts |
| ToggleVoice | enabled | Siri, Control Center, Action Button |
| GetModelStatus | - | Widget, Live Activity |
| GetBenchmarks | model | Widget, Spotlight |
| ToggleInference | enabled | Control Center, Action Button |
| ExportConversations | format, includeModels | Shortcuts, Share Sheet |
| ImportModel | file, source | Share Sheet, Files |
| ClearHistory | confirm | Siri, Shortcuts |
| SetSystemPrompt | prompt | Siri, Shortcuts |
| ToggleReasoning | enabled | Siri, Shortcuts |
| ExportBenchmarks | format | Shortcuts, Share Sheet |

### 6.2 WidgetKit (4 Widgets)
| Widget | Sizes | Features |
|--------|-------|----------|
| ModelStatus | Small, Medium, Large, Accessory | Current model, status, quick switch |
| QuickPrompt | Small, Medium | One-tap prompts, voice trigger |
| TokenUsage | Small, Medium, Large | Live tok/s, tokens, latency |
| Benchmark | Medium, Large | Recent PP/TG, model comparison |

### 6.3 Live Activities (3 Types)
| Activity | Duration | Updates |
|----------|----------|---------|
| Inference | Session | tok/s, tokens, latency, model |
| Download | Background | Progress, speed, ETA |
| Benchmark | 30s | PP, TG, memory, thermal |

### 6.4 Control Center Controls
- Model Toggle (cycle through recent)
- Voice Toggle (start/stop listening)
- Inference Toggle (pause/resume)
- Model Selector (menu with all models)

### 6.5 App Shortcuts
- "Ask JARVIS..." → voice input
- "Switch to Qwen 2B" → quick model switch
- "New chat with LFM2" → instant new conversation
- "Run benchmark" → quick performance test

---

## 7. ADVANCED SETTINGS

### 7.1 Inference Settings
- **Sampling**: temperature (0-2), topP (0.05-1), topK (0-200), minP (0-1), repeatPenalty (1-1.5), maxTokens (64-4096)
- **Context**: 2048, 4096, 8192, 16384 (auto-reload)
- **System Prompt**: Full editor with presets (JARVIS, Coding, Creative, Analysis)
- **Thinking**: Enable/disable, max tokens, fold threshold

### 7.2 Advanced Inference (PocketPal-style)
- **GPU Layers**: -1 (all), 0 (CPU), N (specific)
- **Flash Attention**: Auto/On/Off
- **KV Cache Type**: F16, q8_0, q4_0
- **Context Size**: 2048, 4096, 8192, 16384
- **Batch Size**: 512 (prefill), 512 (ubatch)
- **CPU Threads**: 4-6
- **Speculative Decoding**: On/Off + Draft Model selector
- **KV Cache Quantization**: F16, q8_0, q4_0
- **Memory Mapping**: On/Off
- **Memory Lock**: On/Off (default off)
- **Image Max Tokens**: 512 (vision)

### 7.3 Model Settings
- **Default Quantization**: Q4_K_M, Q5_K_M, Q8_0, IQ4_XS, Q2_K
- **Context Length**: Per-model or global
- **Auto-load on Launch**: On/Off
- **Auto-switch to Remote**: On failure

### 7.4 Voice Settings
- **STT Model**: tiny/base/small (Whisper.cpp)
- **TTS Voice**: Kokoro voices + Phonon
- **Wake Word**: "Hey JARVIS" / custom
- **VAD Sensitivity**: Low/Medium/High
- **Auto-play TTS**: On/Off
- **Streaming TTS**: On/Off

### 7.5 Privacy
- **Analytics**: Off by default
- **Crash Reporting**: On by default
- **Share Usage**: Off
- **Local Processing Only**: On (enforced)
- **No Cloud Logging**: Enforced

### 7.5 Backup & Sync
- **Auto Backup**: Daily/Weekly/Monthly
- **iCloud Sync**: On/Off
- **Include Models**: Off (too large)
- **Export Format**: JSON, Markdown, CycloneDX, SPDX
- **Tailscale Mesh Sync**: On/Off

---

## 8. VOICE MODE (STT + TTS)

### 8.1 STT (Whisper.cpp)
- Models: tiny (39MB), base (74MB), small (244MB), medium (769MB)
- Language detection + manual override
- VAD with configurable sensitivity
- Streaming partial results
- Punctuation + capitalization

### 8.2 TTS (Kokoro + Phonon)
- Kokoro: 82MB, 54 voices, 8 languages
- Phonon: Core ML on iOS, faster
- Voice selection: alloy, echo, fable, onyx, nova, shimmer + custom
- Streaming TTS with interruption
- SSML support for emphasis

### 8.3 Wake Word
- "Hey JARVIS" (default)
- Custom wake word training
- Always-on (with battery warning)
- Privacy: on-device only

---

## 9. BENCHMARKING & TELEMETRY

### 9.1 Benchmark Types
- **Prompt Processing (PP)**: tok/s during prefill
- **Token Generation (TG)**: tok/s during decode
- **Memory**: Peak RAM, KV cache size
- **Thermal**: Sustained performance over 60s
- **Battery**: mAh per 1000 tokens

### 9.2 Benchmark Modes
- Quick (64 tokens, 1 run)
- Standard (128 tokens, 3 runs, median)
- Sustained (512 tokens, 10 min)
- Thermal (continuous until throttle)

### 9.3 Leaderboard
- Local storage + optional upload to PocketPal leaderboard
- Device model, iOS version, model, quantization, settings
- Anonymous or signed (Apple ID)

---

## 10. SECURE SYNC & BACKUP

### 10.1 Tailscale Mesh Sync
- Conversations, settings, benchmarks
- End-to-end encrypted
- Conflict resolution (last-write-wins + manual)
- Selective sync (exclude models)

### 10.2 Backup
- Auto: daily/weekly/monthly
- iCloud Drive + local
- Export: JSON, Markdown, CycloneDX SBOM, SPDX
- Selective: conversations only / include models

### 10.3 Export/Import
- Formats: JSON, Markdown, CycloneDX SBOM, SPDX
- Selective: conversations, models, settings, benchmarks
- Share sheet integration

---

## 11. DEVICE CAPABILITIES (iPhone 17 / iOS 26.6)

### 11.1 Hardware Targets
| Device | RAM | Neural Engine | Metal | Max Model |
|--------|-----|---------------|-------|-----------|
| iPhone 17 Pro | 12GB | 35 TOPS | Metal 3 | 4B Q8 |
| iPhone 17 | 8GB | 35 TOPS | Metal 3 | 2B Q8 |
| iPhone 16 Pro | 8GB | 35 TOPS | Metal 3 | 2B Q8 |
| iPhone 16 | 8GB | 35 TOPS | Metal 3 | 1.2B Q8 |
| iPhone 15 Pro | 8GB | 35 TOPS | Metal 3 | 2B Q8 |

### 11.2 iOS 26.6 Features
- Foundation Models framework (on-device Apple LLM)
- App Intents domains (12+ domains)
- Assistant Schemas (natural language → intent)
- Writing Tools integration
- Genmoji / Image Playground
- Private Cloud Compute fallback

---

## 12. IMPLEMENTATION PRIORITY

### Phase 1: Core Identity & Inference (Week 1)
- [ ] JARVISIdentity system
- [ ] Unified InferenceEngine with backend selection
- [ ] Speculative decoding
- [ ] Advanced ModelLoadConfig
- [ ] Updated ModelCatalog (20+ models)

### Phase 2: Chat UI & System Integration (Week 2)
- [ ] PremiumChatView with all features
- [ ] App Intents (15+)
- [ ] WidgetKit (4 widgets)
- [ ] Live Activities (3 types)
- [ ] Control Center controls

### Phase 3: Advanced Features (Week 3)
- [ ] Speculative Decoding
- [ ] Voice Mode (STT + TTS + Wake Word)
- [ ] Advanced Inference Settings
- [ ] Foundation Models integration
- [ ] Multimodal (vision)

### Phase 4: Polish & Launch (Week 4)
- [ ] Benchmarks + Leaderboard
- [ ] Secure Sync + Backup
- [ ] Voice Mode (Wake word)
- [ ] Accessibility + Localization
- [ ] CI/CD + TestFlight

---

## 13. TECHNICAL DEBT TO FIX
- Remove all `print()` statements → use `Logger`
- Add comprehensive error handling with `LocalizedError`
- Add Swift Concurrency `Sendable` conformance everywhere
- Add `@MainActor` isolation where needed
- Add unit tests for critical paths
- Add UI tests for critical flows
- Add performance benchmarks in CI
- Add SwiftLint + SwiftFormat
- Document public APIs with DocC

---

## 14. DEPENDENCIES TO ADD
```yaml
# Package.swift additions
.package(url: "https://github.com/huggingface/swift-transformers", from: "0.1.0")
.package(url: "https://github.com/ml-explore/mlx-swift", from: "0.1.0")
.package(url: "https://github.com/argmaxinc/WhisperKit", from: "0.1.0")
.package(url: "https://github.com/huggingface/candle", from: "0.1.0")
```

---

## 15. SUCCESS CRITERIA
- ✅ Build passes on GitHub Actions (iOS 17+)
- ✅ All 15+ App Intents work in Siri/Shortcuts
- ✅ 4 Widgets + 3 Live Activities functional
- ✅ Speculative decoding achieves 1.8x+ speedup
- ✅ Voice mode: STT < 500ms latency, TTS < 200ms
- ✅ Benchmarks: Qwen 2B Q4_K_M > 35 tok/s on iPhone 17
- ✅ Memory: < 3GB for 2B model, < 1GB for 1B model
- ✅ Battery: < 5% per hour of active chat
- ✅ Thermal: Sustained > 20 tok/s after 10 min
- ✅ All tests pass (unit + UI + integration)
- ✅ TestFlight build uploads successfully

---

*This specification represents the complete vision for JARVIS-NEXT. Each section should be implemented as a separate PR with tests.*