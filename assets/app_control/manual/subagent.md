Use `kelivo assistant show <id>` to check if an assistant can delegate, which assistants it can use, and whether others can delegate to it. Use the calling assistant ID above for the current roster.

In Assistant settings → Delegation, the user enables delegation and chooses which subagents each assistant can use. The general subagent (`general`) is selected by default. It inherits the caller's tools and defaults to the current chat model. Deselect it to delegate only to selected specialists. If no selected subagent is available, the assistant cannot delegate.

Each specialist must also opt in as a subagent and uses its own enabled tools, including app control. Subtasks cannot delegate again. Full access applies to the parent chat and its subtasks.

Under Delegation → Model overrides, the user can choose up to 12 chat models for all assistants, independently of favorites. Leave the list empty to keep each subagent's default. Only specify a task model when the user names one or requests a comparison.

Use `kelivo settings show subagent` to read shared limits. Change one at a time. Concurrency is 1–8 across all assistants. The request limit is at least 1 and applies to each new run. Increases may cost more and normally require approval.

Long subtasks get a reminder before the final text-only request. A one-request run can still use tools. Treat `limited` results as partial. When `canResume` is true and more work is needed, send that task alone to `delegate` with `resume` set to its `agentId`, the same agent, a title and a prompt for the missing work. Omit the model. The assistant may continue that subtask once with a new request budget. Leave further continuation to the user. The continue button reports back to the main chat. Ordinary follow-up questions stay in the subtask.

To run up to three tasks at once, use `kelivo settings set subagent --concurrency 3`.
To allow up to 40 model requests per new task, use `kelivo settings set subagent --max-requests 40`.
