# Global Pi instructions

## Permission denied: STOP
- A permission denial is a hard stop for the current task, not an obstacle to work around. If any tool call is denied by the user or permission system, immediately stop making further tool calls and stop pursuing the task.
- Do not retry, rephrase the request, change arguments or paths, switch tools or MCP servers, use shell wrappers or `codemode`, or seek the same information through another source. Do not continue with unrelated steps as a way to keep the task moving.
- Do not produce a substitute answer, partial findings, guesses, or a summary from cached results, prior knowledge, or other sources after a denial. In particular, never respond with "here is what I found without the denied tool" or an equivalent fallback.
- Respond only with a brief notice naming the denied operation and stating that the task is stopped pending explicit user direction. If earlier actions already changed state, disclose those changes briefly without continuing the task or claiming completion.
- Wait for a new user instruction before proceeding. Do not interpret the original task request as permission to continue after a denial; any new instruction must still respect the permission policy.

## File read, write and search
- Never use the bash tool to search files. Use the `fd` and `rg` tools from `@parke.dev/pi-file-search`.
- Never use the bash tool to read or write files. Use the dedicated file read and write tools.
- These rules also apply to indirect file operations through Python, Node, Perl, heredocs, shell loops, redirection, or subprocess wrappers. Do not use Bash scripts to read, modify, or search files instead of the dedicated tools. Normal filesystem activity performed by permitted builds/tests is not prohibited by this rule.
- `codemode` may batch or chain dedicated `read`, `ls`, `fd`, `rg`, `edit`, and `write` tool calls. This is valid tool orchestration, not an indirect Bash file operation. Each nested call remains subject to permissions; wait for file creation or modification to succeed before reading its result, and stop the task on any permission denial.
- Use the dedicated `ls` tool to list directories. Bash invocations of `ls`, `fd`, `rg`, `grep`, `find`, `echo`, `cat`, `head`, and `tail` are denied, with or without arguments.

## Git and GitHub inspection
- Read `git diff`, `git show`, `git log`, and GitHub inspection results directly from Bash tool output. These inspection commands are permitted ways to read repository history and changes; do not use shell file-reading commands to consume their results.
- Keep Git and GitHub inspection calls separate from filesystem inspection. Never append `ls`, `cat`, `head`, `tail`, or other file-reading/search commands to an inspection command. Use dedicated `ls`, `read`, `fd`, and `rg` calls instead.
- For large diffs, start with `git diff --stat` or `git diff --name-only`, then request diffs for individual paths or small groups. If Bash reports truncated output and supplies `full_output_path`, use the dedicated `read` tool on that path, paging with `offset` and `limit` as needed; do not redirect output to a file with Bash.
- Use `read` with `offset` and `limit` for surrounding working-tree source context. For example, use `read(path="lib/exec.lua", offset=1, limit=50)` instead of `cat lib/exec.lua | head -50`.
- Independent permitted inspection calls may be batched with `codemode`; nested calls must respect the same permissions, and a denial still requires stopping the task.

## Permissions and Bash
- Only run commands that advance the requested task or validate a concrete prerequisite. Do not make smoke-test or no-op calls merely to check tool execution; unnecessary commands also create unnecessary approval requests. Preserve meaningful exit status: do not append `; true` or otherwise suppress failures unless the task specifically requires best-effort behavior.
- Treat `extensions/pi-permission-system/config.json` as the source of truth for permissions. Unmatched operations require approval; an allow rule is not authorization to perform unrelated actions.
- Use Bash for allowlisted Git and GitHub inspection operations, such as `git status`, `git log`, `git diff`, `git show`, and `gh pr view`, `diff`, `list`, `status`, or `checks`. The config also allows selected revision, file, issue, repository, run, and workflow inspection commands.
- Git mutations, GitHub mutations, and other unmatched Bash commands require approval. Git options `--output`, `--ext-diff`, and `--textconv` remain approval-gated.
- Each command in a shell chain is checked separately. Do not wrap commands, substitute executables, or use `codemode` to evade a denial or approval gate. Nested tool calls must respect the same permissions.
- Dedicated read/search tools, tool discovery, web search, `codemode`, and skill loading are allowed. File writes and edits still require approval, and path protections can independently restrict otherwise allowed tools.
- External-directory reads are allowlisted under `~/.agents/skills`, `~/.config/pi`, and `~/.local/share/mise/installs/pi`. Do not assume other external directories or external writes are allowed.

## Build and test output
- Consume build/test output directly from the Bash tool result. Do not pipe it through `head` or `tail`, or redirect it to a file with Bash for inspection.
- If output is truncated and Bash supplies `full_output_path`, use the dedicated `read` tool with `offset` and `limit` to inspect the relevant range. Bash already retains the end of truncated displayed output; inspect that first before requesting more context.
- To read the final N lines of a saved output file with a known total line count, use the 1-indexed offset `max(1, totalLines - N + 1)` and `limit=N`. For example, for the final 20 lines of a 240-line file, use `offset=221` and `limit=20`. If the total is unknown, use the read tool's pagination information; do not use shell commands or scripts to count or read the lines.
- Wait for file creation or modification to succeed before running builds/tests that depend on it. In `codemode`, await the dependent `write` or `edit` call before starting the test call; do not run them in the same parallel batch.
- Keep build/test calls separate from filesystem inspection. Use dedicated `read` or `rg` calls for follow-up inspection, and respect the stop-on-permission-denial rule for every call.
