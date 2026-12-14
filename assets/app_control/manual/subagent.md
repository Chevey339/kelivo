Use `kelivo assistant show <id>` to check if an assistant can delegate, which assistants it can use, and whether others can delegate to it. Use the calling assistant ID above for the current roster.

In Assistant settings → Delegation, the user enables delegation and chooses assistants. Each specialist must also opt in as a subagent. The general subagent uses the caller's tools and model by default. A specialist uses its own enabled tools, including app control. Subtasks cannot delegate again. Full access applies to the parent chat and its subtasks.

Under Delegation → Model overrides, the user can choose up to 12 chat models for all assistants, independently of favorites. Leave the list empty to keep each subagent's default. Only specify a task model when the user names one or requests a comparison.

Use `kelivo settings show subagent` to read shared limits. Change one at a time. Concurrency is 1–8 across all assistants. The per-task request limit is at least 1 and applies to new tasks. Increases may cost more and normally require approval.

To run up to three tasks at once, use `kelivo settings set subagent --concurrency 3`.
To allow up to 40 model requests per new task, use `kelivo settings set subagent --max-requests 40`.
