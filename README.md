# OpenCodex patch: Gemini through the Antigravity CLI

[OpenCodex](https://github.com/lidge-jun/opencodex) can serve Gemini models in the Codex app by driving the Antigravity CLI (`agy acp`). This patch for OpenCodex 2.100.11 makes those Gemini models behave more like Claude or GPT in Codex. It keeps one agy session per Codex chat, reports token usage so Codex can compact long chats, and turns agy's quota and failure notices into errors.

Tested with OpenCodex 2.100.11, Antigravity CLI 1.5.20 and the Codex app server 0.172 on Linux.

## What changes

- **One agy session per chat.** OpenCodex keeps each chat's agy process (up to 6 idle processes, 15 minutes each) and continues its session after every Codex tool call, so Gemini doesn't reread the whole conversation. Gemini's prompt cache then covers most of each step. The approach follows Multica PR 11690.
- **Resume.** When the process is gone, for example after a proxy restart, the chat's next turn within 30 minutes resumes the saved session in a new process. This also applies after you press Stop or a turn fails.
- **Older history on fresh sessions.** agy cuts a single message at about 192 KB. A fresh session sends the latest ~180 KB of the chat as the message, and up to 300 KB of earlier conversation in agy's own system prompt (`_meta.antigravity.systemPrompt.append`), which agy doesn't cut. Codex's instructions go there too.
- **Token usage.** Every response reports the size of the chat, so Codex shows how full the context is and compacts automatically. agy's own token counts go to the OpenCodex usage log when agy reports them.
- **Compaction.** Codex's compaction request keeps the chat's tools and instructions, so it continues the chat's agy session and Gemini writes the summary from the conversation it already has.
- **Errors.** agy's "Individual quota reached" notice becomes a quota error, and its "agent executor error" notice becomes an ordinary failure. Neither is saved in the chat as Gemini's answer. For the quota error, Codex shows its standard "Quota exceeded" message, and the reset time is in the OpenCodex request log.
- **Waiting.** A hook blocks agy's own timer tool (`schedule`), because a Codex chat can't wake agy later. Gemini is told to wait inside a Codex tool call, such as a command that sleeps or polls. agy's plan and checklist tools no longer break session reuse.
- **Long tool results.** A tool result over 40 KB keeps its beginning and end, and Gemini is told to split large file reads over several calls.

Session reuse, resume and compaction in the chat's session apply to the Gemini 4 Neon, Gemini 4 Carbon and the two Orchestrator models, and only when OpenCodex runs on Linux. Other models and platforms start a fresh agy session for every request.

## Policy change

OpenCodex refuses some turns on this route, citing Google's terms for `agy acp`, which cover interactive, user-directed use. This patch lets Codex's **automatic compaction** of a Gemini chat run on Gemini. Sub-agent turns, Codex memory turns and combo routing are still refused, so a sub-agent started from a Gemini chat needs a GPT or Claude model.

To keep OpenCodex's original rule, copy `src/adapters/agy-acp/policy.ts` back from the backup that `apply.sh` makes. Codex then can't compact a Gemini chat automatically, and you run `/compact` yourself.

## Install

You need OpenCodex 2.100.11 installed with npm (`npm install -g @bitkyc08/opencodex@2.100.11`), the Antigravity CLI signed in (run `agy` once), and the `patch` command.

```bash
git clone https://github.com/liyy2/opencodex-agy-patch.git
cd opencodex-agy-patch
./apply.sh
ocx restart
```

`apply.sh` finds the installed package with `npm root -g` and checks that it is version 2.100.11. It then checks that the patch applies, copies the package's `src` folder to `~/.opencodex/agy-patch-backup-<time>`, and applies the patch. If the package lives somewhere else, set `OPENCODEX_PKG` to its folder. `OPENCODEX_AGY_PATCH_BACKUP` picks a different backup folder. If npm installs global packages in a system folder, run the script with the permissions that folder needs.

`ocx update` replaces the patched files, and the patch only fits 2.100.11.

To undo the patch:

```bash
patch -R -p1 -d "$(npm root -g)/@bitkyc08/opencodex" < opencodex-2.100.11-agy-acp.patch
ocx restart
```

## If agy needs a proxy

OpenCodex starts `agy` with a minimal environment. If agy can only reach Google through an HTTP proxy, point `OPENCODEX_AGY_BIN` at a small wrapper in the environment where you start OpenCodex:

```sh
#!/bin/sh
export HTTPS_PROXY=http://proxy.example:8080 HTTP_PROXY=http://proxy.example:8080
exec /path/to/agy "$@"
```

## Optional: Claude's tools for the Gemini rows

The Codex app reads each model's tools from its model catalog. If you list the Gemini models in a hand-maintained catalog (`model_catalog_json` in `~/.codex/config.toml`), copy these fields from one of your Claude rows onto the Gemini rows, then restart the Codex app server. With them, Gemini gets web search, the async question and message tools, the clock and sub-agents. Example values:

```json
"experimental_supported_tools": ["request_user_input_async", "send_message_to_user_async", "clock", "literature_search_query", "multi_agent_v2_in_code_mode"],
"web_search_provider": "standalone",
"multi_agent_version": "v1"
```

## Known limits

- **History on fresh sessions:** a fresh session carries at most ~480 KB of the chat. agy also trims long sessions on its own: one session dropped from about 486k input tokens per step to about 86k.
- **Cost of a fresh session:** about 90k Gemini tokens for agy's own prompt and the latest messages, plus up to ~90k more for the earlier history on a long chat.
- **Stopped turns:** after a Stop, the agy session still holds the stopped message, so Gemini sees it twice in the next turn.
- **Orchestrator models:** they run one executor step per plan, because every Codex tool call ends agy's turn.
- **Quota error:** Codex's message for it doesn't show when the quota resets.

## License

The patch modifies OpenCodex, which is MIT-licensed. [LICENSE](LICENSE) is OpenCodex's license and covers this patch too.
