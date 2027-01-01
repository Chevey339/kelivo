# Zero-auth Streamable HTTP MCP examples

Some public MCP servers expose a Streamable HTTP endpoint that requires no API
key or OAuth login. They are useful for trying MCP on mobile and desktop
without setting up a local STDIO runtime or provisioning credentials.

Add a server from the MCP page with **Import JSON** (or add it manually):

```json
{
  "mcpServers": {
    "healthvietnam": {
      "type": "http",
      "url": "https://healthvietnam.com/mcp"
    }
  }
}
```

## Health Vietnam

- **Endpoint:** `https://healthvietnam.com/mcp`
- **Transport:** Streamable HTTP
- **Authentication:** none (no API key or OAuth)
- **Source:** <https://github.com/healthvietnam/healthvietnam.com>
- **Tools:** read-only medical guides, health topics, a medical knowledge
  graph, clinical and WHO Asia-Pacific calculators, a medical directory, and
  healthcare jobs across 15 languages.
- **Companion Agent Skills:** 5 `SKILL.md` packs installable with
  `npx skills add healthvietnam/healthvietnam.com`.

> Health Vietnam is a third-party service maintained by its authors, not by
> Kelivo. Its tools are educational and non-diagnostic; do not submit personal
> health information (PHI). Review a public server's privacy and data handling
> practices before connecting it.

To add your own zero-auth Streamable HTTP example to this page, open a pull
request with the endpoint, available tools, and confirmation that it requires
no credentials.
