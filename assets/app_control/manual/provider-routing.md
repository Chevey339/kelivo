Each provider has a default API. A chat model can use a different API at the same address. Use `kelivo provider models show Relay --model writer` to see its upstream ID, protocol and key group.

Set the wire format with `kelivo provider models set Relay --model writer --protocol anthropic`. The choices are `openai` for Chat Completions, `responses`, `anthropic` for Claude Messages, and `gemini`. Use `auto` to follow the provider. An unavailable API returns an error. OAuth, Vertex AI, fal and non-chat models manage their own protocols.

Use `kelivo provider key-group list --provider Relay` to find the existing groups. To add a group, use `kelivo provider key-group add --provider Relay --name Economy --price-rate 0.5`. The price multiplier affects cost estimates. Use `inherit` for the provider rate. Move an existing key with `kelivo provider key set Secondary --provider Relay --key-group Economy`. Key values stay write-only.

Enable rotation with `kelivo provider set Relay --multi-key true`. Keys rotate only within the chosen group. A missing or disabled group blocks the request. Use `kelivo provider models fetch Relay` to see the available upstream IDs by group. To keep a second entry for the same upstream model, use `kelivo provider models add Relay --model writer-economy --upstream writer --key-group Economy`. Use `--key-group default` to move an entry to the default group.
