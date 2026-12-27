# Message appearance
The app shares its default, frosted or solid surface choice across bubbles. User and assistant bubbles can have separate colors, opacity, border width, corner radius, text color and frosted blur. Thinking/tool cards can use their own overrides on a frosted or solid surface. Colors may differ for light and dark themes.
Example: `kelivo message-style set assistant --radius 18`.
See `kelivo message-style --help` and `kelivo settings show display`.

Use `kelivo settings set display --quota-remaining true` to show remaining subscription quota on provider cards, in the model picker and in chat. The default is used quota. Account balances always show available funds.
