# Gemini in Codex through the Antigravity CLI

This [patch](opencodex-2.100.11-agy-acp.patch) for [OpenCodex](https://github.com/lidge-jun/opencodex) **2.100.11** lets Gemini use Codex tools, continue a chat across tool calls and resume after a proxy restart. It uses the `antigravity-acp` provider and the Google account signed in to `agy` on the proxy host.

**Keep the proxy on a trusted, single-user loopback listener.** This patch allows local subagents, memory turns, automatic compaction, combo routing and fallback by default. It leaves your model choices unchanged. OpenCodex still refuses remote ACP requests, but a relay that hides the original peer can make them appear local.

## Install

Use a clean copy of OpenCodex 2.100.11. You need Bash, Node.js, npm, Git, GNU `patch` and Antigravity CLI 1.5.3 or newer. Sign in on the proxy host with `agy acp --login`. Leave API keys and account pools off the ACP provider.

```bash
npm install -g @bitkyc08/opencodex@2.100.11
git clone https://github.com/liyy2/opencodex-agy-patch.git
cd opencodex-agy-patch
./apply.sh
```

**Already using the previous patch?** [Undo it](#undo) with your old checkout before pulling, or reinstall the clean npm package. Then run `git pull --ff-only` and `./apply.sh` in the checkout. The new patch includes all earlier changes.

The installer checks the version, runs a dry run, backs up `src` and applies the patch. Override either default if needed.

| Variable | Default |
| --- | --- |
| `OPENCODEX_PKG` | `$(npm root -g)/@bitkyc08/opencodex` |
| `OPENCODEX_AGY_PATCH_BACKUP` | `~/.opencodex/agy-patch-backup-<timestamp>` |

Restart the proxy through its supervisor or use `ocx restart` for a manually managed proxy. Enable **Antigravity CLI (ACP, local)** in OpenCodex and select a model your CLI offers, such as `antigravity-acp/gemini-4-neon`.

`ocx update` replaces the patched files. This patch fits only 2.100.11.

## Session reuse and limits

Linux supports session reuse for `gemini-4-neon`, `gemini-4-carbon`, `gemini-pro-orchestrator-neon` and `gemini-pro-orchestrator`. Other models and platforms start a fresh session per request.

OpenCodex sends only new messages when the chat identity, transcript, assistant output and pending tool call match. Subagents need their own thread IDs. Changing the model, reasoning effort, instructions, tools or CLI executable can start a fresh session.

| What OpenCodex keeps | Limit |
| --- | --- |
| Idle `agy` processes | Six for up to 15 minutes each |
| Resume checkpoints in `agy-acp-sessions.json` | 64 for up to 30 minutes from saving, including across proxy restarts |
| Recent text on a fresh session | 180,000 bytes |
| Earlier text on a fresh session | Up to 300,000 bytes marked as history in the system prompt when `agy` supports appending to it |
| Each tool result | 40,000 bytes, keeping both ends |

A stopped or failed continuation can resume from the previous checkpoint. The CLI may still remember the interrupted message. Completed tool actions remain in effect.

OpenCodex estimates context use from the full chat and records CLI token counts when available. Compaction keeps the instructions and tool definitions so Gemini can summarize in the existing session. A fresh session can lose older history, so consider `/compact` before changing models in a long chat.

## Tools and errors

- **Tool execution.** The MCP bridge captures calls for Codex to run with its sandbox and approvals. On POSIX systems, hooks block `agy`'s timer and built-in tools for commands, files, subagents, workflows, web search and questions. Gemini gets guidance on splitting large reads, waiting inside a client call and formatting math in Markdown tables.
- **Discovery.** OpenCodex waits for the MCP helper to serve the tool list before sending a prompt. A missing acknowledgement triggers one retry with a fresh worker. ACP accepts up to 1,024 tools, 4 MiB per description and 16 MiB per catalog. CodeBuddy keeps its own limits.
- **Continuation after tools.** The bridge handles direct calls and `call_mcp_tool` wrappers with JSON arguments. It matches freeform and integer arguments as Codex receives them, preserving the session when Codex reformats a call.
- **Quota and capacity.** OpenCodex stops CLI retries when the log shows HTTP 429 on attempt two or a capacity error (HTTP 503) on attempt four. A 503 remains retryable. Quota messages include the reset interval when available.
- **Account verification.** Google verification notices, API errors and executor failures appear as errors in Codex. If asked to verify, run `agy` on the proxy host, send a message, follow the verification link and retry.

## Optional setup

### Hand-maintained Codex model catalog

When Codex integration is off and OpenCodex has no record of injecting the catalog, its stop and restore paths leave the catalog alone. This applies to all rows, including manually added Gemini models.

If you use `model_catalog_json`, these fields on a Gemini row enable the corresponding tools in compatible Codex clients. Restart the Codex app server after editing the catalog.

```json
{
  "experimental_supported_tools": [
    "request_user_input_async",
    "send_message_to_user_async",
    "clock",
    "literature_search_query",
    "multi_agent_v2_in_code_mode"
  ],
  "web_search_provider": "standalone",
  "multi_agent_version": "v1"
}
```

### HTTP proxy for agy

OpenCodex starts `agy` with a limited environment. If the CLI needs an HTTP proxy, set `OPENCODEX_AGY_BIN` in the OpenCodex startup environment to the absolute path of an executable wrapper. Replace the example proxy URL and binary path below.

```sh
#!/bin/sh
export HTTPS_PROXY=http://proxy.example:8080 HTTP_PROXY=http://proxy.example:8080
exec /path/to/agy "$@"
```

## Undo

From the checkout that supplied the installed patch, run the following commands. Restart the proxy afterward. If the dry run fails, check for other local edits before restoring the backup.

```bash
pkg="${OPENCODEX_PKG:-$(npm root -g)/@bitkyc08/opencodex}"
patch_file=opencodex-2.100.11-agy-acp.patch
patch --dry-run -R -p1 -d "$pkg" < "$patch_file" &&
  patch -R -p1 -d "$pkg" < "$patch_file"
```

## Verification and license

Applying this patch to the npm release of 2.100.11 reproduced all 2,866 source files from the running Linux installation byte for byte. Reversing it restored all 2,864 original files.

The session reuse design draws on Multica PR 11690. The patch follows OpenCodex's [MIT license](LICENSE).
