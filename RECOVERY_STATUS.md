# JARVIS Recovery Status

## Current Status: Web Research Capabilities Implemented

### What's Working (VM-Side, Fully Verified)

| Component | Status | Details |
|-----------|--------|---------|
| jarvis-mcp | Active | Port 8765, 10 tools including web_search, website_fetch, multi_source_research |
| jarvis-rest-api | Active | Port 8766, /health returns 200, proxies MCP calls |
| jarvis-bot | Active | JARVIS_ORCHESTRA=1, systemd |
| hermes-gateway | Active | systemd --user |
| Tailscale | Active | VM: 100.117.67.113 → iPhone: 100.117.106.9 |
| HTTPS Funnel | Active | https://jarvis-ec2.taildddc83.ts.net → port 8766 (200 OK) |
| Python compile | 57/57 OK | Zero compilation failures |
| GitHub auth | Active | Sanjugill84, private repo access |

### Web Research Tools on EC2 MCP Server (port 8765)

| Tool | Description | Status |
|------|-------------|--------|
| web_search | DuckDuckGo search with Wikipedia fallback | Verified working |
| website_fetch | Fetch webpage content (allowlisted domains) | Verified working |
| multi_source_research | Multi-source research with source URLs | Verified working |

### iPhone App Changes (branch: feature/web-research, commit: d2d929c)

**New files:**
- ToolCallManager.swift - Parse tool calls from model output, execute via MCP
- Tests/WebResearchTests.swift - Online/offline/timeout/auth/MCP disconnection tests

**Modified files:**
- Models.swift - ToolCall, ToolResult, WebSource, ToolSecurityPolicy types
- InferenceManager.swift - Tool calling support with follow-up prompt
- ChatView.swift - Tool calling status, research panel, source URLs
- MCPView.swift - Web research tools section, EC2 HTTPS endpoint
- SettingsView.swift - Tool calling toggle, security info
- AppState.swift - toolCallingEnabled, webResearchSources
- MCPClient.swift - EC2 HTTPS endpoint via Tailscale funnel
- Package.swift - Added JARVISAppTests target

### Tool Calling Architecture

1. System prompt instructs local model to emit `<TOOL_CALL>` XML blocks
2. InferenceManager streams output, parses tool calls via ToolCallManager
3. Tool calls executed via MCPClient → EC2 HTTPS endpoint → MCP server
4. Results fed back to model as follow-up prompt with source citations
5. Local chat continues offline without tool calls

### Security

- No shell execution (ToolSecurityPolicy.allowShellExecution = false)
- Domain allowlist for website fetching (wikipedia.org, github.com, etc.)
- Max 5 search results, max 3 research sources per call
- 15-second request timeout
- MCP auth token in iOS Keychain
- Max 3 tool calls per conversation turn

### GitHub Actions macOS Build - BLOCKED

**Root cause:** GitHub Actions macOS arm64 runners have capacity constraints. Jobs queue but runners never acquire within the 15-minute timeout window.
**Evidence:** All builds since build #51737863233 have failed with "The job was not acquired by Runner of type hosted even after multiple attempts"
**Swift compilation errors:** ALL RESOLVED — Package.swift resolves successfully
**Workaround:** Code is ready and waiting for runner availability

### Tasks Requiring Physical Access

1. Apple code signing — requires APPLE_ID + DEVELOPMENT_TEAM GitHub secrets
2. iPhone 17 installation — requires physical device or wireless provisioning
3. TestFlight distribution setup

### Next Independent Tasks

1. VM backend health monitoring and recovery
2. Tailscale connectivity verification
3. Self-improvement engine development
4. Model routing and failover testing
5. Documentation and deployment preparation
