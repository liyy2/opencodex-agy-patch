# Gemini in Codex through the Antigravity CLI

This [patch](opencodex-2.100.35-agy-acp.patch) for [OpenCodex](https://github.com/lidge-jun/opencodex) **2.100.35** lets Gemini run subagents in Codex, compact its own chats and continue one `agy` session across tool calls. It uses the `antigravity-acp` provider and the Google account signed in to `agy` on the proxy host. It also fixes [Claude chats that get stuck](#claude-chats) after a compaction or a proxy restart.

**Keep the proxy on a trusted, single-user loopback listener.** This patch allows local subagents, memory turns, automatic compaction, combo routing and fallback by default. It leaves your model choices unchanged. OpenCodex still refuses remote ACP requests, but a relay that hides the original peer can make them appear local. Starting the proxy with `OCX_AGY_ACP_DELEGATION=1` admits remote requests too.

The [2.100.11 patch](opencodex-2.100.11-agy-acp.patch) is still here, and the installer picks the patch that matches your version. Its behavior is described in the [earlier README](https://github.com/liyy2/opencodex-agy-patch/blob/05cfc4c/README.md).

## Install

Use a clean copy of OpenCodex 2.100.35. You need Bash, Node.js, npm, Git, GNU `patch` and Antigravity CLI 1.5.3 or newer. Sign in on the proxy host with `agy acp --login`. Leave API keys and account pools off the ACP provider.

```bash
npm install -g @bitkyc08/opencodex@2.100.35
git clone https://github.com/liyy2/opencodex-agy-patch.git
cd opencodex-agy-patch
./apply.sh
```

**Moving from patched 2.100.11?** The `npm install` above replaces the patched files, so you don't need to undo the old patch. Then run `git pull --ff-only` and `./apply.sh` in your checkout.

**Already using an earlier 2.100.35 patch?** [Undo it](#undo) with your old checkout before pulling, or reinstall the clean npm package. Then run `git pull --ff-only` and `./apply.sh`.

The installer finds the patch for the installed version, runs a dry run, backs up `src` and applies the patch. Override either default if needed.

| Variable | Default |
| --- | --- |
| `OPENCODEX_PKG` | `$(npm root -g)/@bitkyc08/opencodex` |
| `OPENCODEX_AGY_PATCH_BACKUP` | `~/.opencodex/agy-patch-backup-<timestamp>` |

Restart the proxy through its supervisor or use `ocx restart` for a manually managed proxy. Enable **Antigravity CLI (ACP, local)** in OpenCodex and select a model your CLI offers, such as `antigravity-acp/gemini-4-neon`.

`ocx update` replaces the patched files. Each patch fits only the version in its name.

## What the patch changes

OpenCodex 2.100.35 has its own session reuse, tool capture and quota detection for `agy`. The patch keeps that code and changes the following behavior.

| Area | Stock 2.100.35 | With this patch |
| --- | --- | --- |
| Codex over HTTP on loopback without an OpenCodex API key | Every request replays the chat in a new session | Continues the chat's `agy` session |
| Local subagent, memory, automatic compaction, combo and fallback turns | Refused with HTTP 403 | Allowed |
| Gemini as a combo member, subagent default, memory or compaction model | Rejected by config validation | Accepted |
| Compaction | Drops the tools from the summary request | Keeps the tools and system prompt, so Gemini summarizes in the chat's own session |
| Stopped or failed turn | Loses the resume checkpoint | Keeps it |
| Long chat in a fresh session | Keeps 180,000 bytes | Adds up to 300,000 bytes of earlier history |
| Persistent HTTP 429 or 503 | Waits for `agy` to finish retrying | Stops on attempt two (429) or four (503) |
| Tool call the bridge misses | Hangs until `agy` times out | Fails after 15 seconds |
| Tool descriptions in Codex code mode | `agy` 1.5.26 or newer shows Gemini only tool names, so it guesses how to use them | Gemini sees the full descriptions, up to 32 KB in total |
| Blank command output in Codex code mode | Gemini retries blindly | Gemini is told to pass output to `text()`, and a blank result says why it is blank |
| Client tools | Up to 128, then code mode only | Up to 1,024, then code mode only |

## Session reuse and limits

Codex must send a chat ID for its session to continue. OpenCodex uses the request's `thread-id`, or its `session-id` when the request is not a subagent. Subagents need their own thread IDs. Changing the model, instructions or earlier messages starts a fresh session.

| What OpenCodex keeps | Limit |
| --- | --- |
| Idle `agy` processes | Eight for up to 15 minutes each |
| Resumable sessions | 64 for up to 30 minutes, in memory |
| Recent text on a fresh session | 180,000 bytes |
| Earlier text on a fresh session | Up to 300,000 bytes marked as history in the system prompt when `agy` supports appending to it |
| Each tool result | 40,000 bytes, keeping both ends |

**Sessions do not survive a proxy restart.** The 2.100.11 patch saved checkpoints to disk. In 2.100.35 the identity that owns a session is random for each proxy process, so the first turn after a restart starts a fresh session with the limits above.

A stopped or failed continuation can resume from the previous checkpoint. The CLI may still remember the interrupted message. Completed tool actions remain in effect.

A fresh session can lose older history, so consider `/compact` before changing models in a long chat.

## Tools and errors

- **Tool execution.** The MCP bridge captures calls for Codex to run with its sandbox and approvals. OpenCodex tells `agy` to disable its timer and its built-in file, command, subagent, workflow and question tools. The patch leaves the CLI's checklist tool on, and gives Gemini guidance on splitting large reads, waiting inside a client call and formatting math in Markdown tables.
- **Discovery.** OpenCodex waits up to two seconds for the MCP helper to serve the tool list before sending a prompt. A missing acknowledgement triggers one retry with a fresh worker. ACP accepts up to 1,024 tools, 4 MiB per description and 16 MiB per catalog. CodeBuddy keeps its own limits.
- **Missed calls.** The 15-second limit is in a helper shared with the CodeBuddy, Claude CLI, Cursor ACP and Qoder bridges, so it applies to them too.
- **Quota and capacity.** A spent quota returns HTTP 429 with the reset interval when available, and Codex stops retrying. A 503 remains retryable.
- **Account verification.** Google verification notices, API errors and executor failures appear as errors in Codex when they are the CLI's whole answer. If asked to verify, run `agy` on the proxy host, send a message, follow the verification link and retry.
- **Logs.** The patch reads retries from a private `agy` log in the session workspace. That log is deleted with the workspace.

## Claude chats

Newer Claude models (Opus, Sonnet and Haiku 5.5 and later, Fable 5.1 and later) sign each thinking block against the exact history before it. If that history changes, the provider refuses the whole request with `Invalid signature in thinking block`, and every later message in the chat fails the same way.

Stock 2.100.35 changes the history of chats with images in two cases:

- **Compaction** replaces images from before the last finished answer with a text note.
- **A proxy restart** forgets how each image was resized, so older images are resized again. A chat needs more than six images for this to happen.

With this patch, OpenCodex asks Anthropic and Azure AI Foundry to drop only the affected thinking blocks, and Claude compaction keeps the images. Keeping them also lets the summary reuse the cached history instead of paying to send it again.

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

OpenCodex 2.100.35 passes `HTTP_PROXY`, `HTTPS_PROXY` and `ALL_PROXY` from its startup environment to `agy`. You can also set `proxy` and `noProxy` on the `antigravity-acp` provider. The wrapper script from the earlier README is no longer needed.

## Undo

From the checkout that supplied the installed patch, run the following commands. Restart the proxy afterward. If the dry run fails, check for other local edits before restoring the backup.

```bash
pkg="${OPENCODEX_PKG:-$(npm root -g)/@bitkyc08/opencodex}"
version="$(node -p "require(process.argv[1]).version" "$pkg/package.json")"
patch_file="opencodex-$version-agy-acp.patch"
patch --dry-run -R -p1 -d "$pkg" < "$patch_file" &&
  patch -R -p1 -d "$pkg" < "$patch_file"
```

## Verification and license

Applying this patch to the npm release of 2.100.35 reproduced all 3,241 source files from the running Linux installation byte for byte. Reversing it restored all 3,237 original files. The installer and undo steps were also checked against 2.100.11.

The session reuse design in the 2.100.11 patch draws on Multica PR 11690. The patches follow OpenCodex's [MIT license](LICENSE).
