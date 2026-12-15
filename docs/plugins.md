# Kelivo plugins

Plugins are small JavaScript packages that can add tools to a chat and
contribute a bounded system-prompt section. They run locally, install
disabled, and never receive network or storage access unless the host
grants it and the manifest declares it.

This document is the contract for the first plugin-host slice. Deferred
features are listed at the end; there is no compatibility shim for other
plugin ecosystems.

## Package format

A plugin is a ZIP archive:

```text
plugin.zip
├── manifest.json
└── lib/
    └── main.js        # path named by manifest.entry
```

Import limits: at most 128 entries, 1 MiB per file, 8 MiB total
uncompressed, compression ratio at most 1000. Entries must be relative
POSIX paths without traversal, drive prefixes, absolute paths, symlinks,
encryption, or case-insensitive duplicates. `manifest.json` must sit at
the archive root and `manifest.entry` must be present in the archive.
Import previews the manifest and file list without executing code or
writing to disk; installation writes to a staging directory and renames
it into place, removing the staging (or renamed) directory if
persistence then fails.

## Manifest

`schemaVersion` must be `1`. Unknown top-level keys are rejected.

| Field | Requirement |
|---|---|
| `id` | Reverse-DNS style ID such as `com.example.hello`; lowercase labels, each at most 63 chars |
| `version` | Strict SemVer, e.g. `1.0.0`, `1.2.3-beta.1+build` |
| `name` | Display name, at most 100 chars |
| `description` | At most 1000 chars |
| `entry` | Relative POSIX path of the entry script, must exist in the archive |
| `tools` | Optional array; see below |
| `configSchema` | Optional JSON Schema (`type: object`); defaults to `{"type": "object"}` |
| `configDefaults` | Optional object; must validate against `configSchema` |
| `httpPermissions` | Optional array; see Network |
| `systemPrompt` | Optional, at most 20,000 chars |

Tool declarations are objects with `name` (lowercase snake_case starting
with a letter, at most 64 chars, unique per plugin), `description`
(required), and `inputSchema` (a JSON Schema with `type: object`).
Declared tools are exposed to the model as
`plugin_<sanitized-id>__<tool>`, where `.` and `-` in the ID become `_`
— for example `plugin_com_example_hello__greet`. A generation builds one
immutable snapshot: plugins are sorted by ID, and any qualified name
colliding with a built-in tool, an MCP tool, or another plugin is
dropped deterministically.

## Lifecycle

- Import → preview → install. Installs always start **disabled** with
  `configDefaults` applied.
- Enable runs the entry once in the sandboxed runtime (validation +
  optional `exports.activate(config)`). Failure leaves the plugin
  disabled with a `loadError` shown in the UI; other plugins are
  unaffected. Every persisted row is loaded and validated independently
  at startup.
- Configure validates against `configSchema` and rejects values over
  16 KiB.
- Disable is immediate. Uninstall deletes the installation directory,
  the plugin's storage namespace, and its persisted row.
- Installation state persists in `ExtensionEntityStore.kindPlugin`; data
  files live under the app-data plugins directory. Plugin state is
  local-only in this slice: it is not part of chat backup/export.

## JavaScript runtime

The entry script sets a global `exports` object. It may define
`activate(config)` and `tools.<name>(args, config)`. Every declared tool
must be a function; undeclared tool exports are rejected at validation.
Tool functions receive JSON arguments and config, and may return a value
or a Promise. The host bridge is frozen:

```js
globalThis.exports = {
  tools: {
    async greet(args, config) {
      const last = await kelivo.storage.get('last');
      await kelivo.storage.set('last', args.who);
      return { message: 'Hello, ' + args.who + '!', previouslyGreeted: last };
    },
  },
};
```

Each invocation runs in a disposable worker isolate with a fresh
QuickJS runtime (`quickjs_engine`, QuickJS-NG). Native interrupt
deadlines, stack (1 MiB), and memory (16 MiB) limits terminate runaway
scripts; the worker is killed when the deadline backstop fires. Limits
per invocation: entry source 512 KiB, arguments+config 64 KiB, result
256 KiB, console output 64 KiB, default timeout 5 s.

A working example is in `examples/plugins/hello/`.

## Tools and approvals

Plugin tools enter the same generation path as built-in and MCP tools:
declarations are appended after MCP declarations, names are reserved
before MCP capture so collisions lose deterministically, and dispatch
goes through the existing `ToolCallPermission` approval flow — a plugin
tool call always requires an explicit approval (or the conversation's
full-access mode) before the host runs it. Built-in-only mode
(`builtInToolsOnly`) advertises no plugin tools. Responses map through
the existing result/error pipeline, including `unknown_tool` for names
absent from the generation snapshot.

## System prompt

Enabled plugins contribute one section each, built from the same
snapshot as the tool declarations, placed after skills and before the
World Book "after" section. Sections are header + `systemPrompt`
(trimmed) + the list of that plugin's routed tool names when tools are
supported. The combined prompt is capped at 24 KiB characters;
entries that would exceed the cap are skipped whole. Plugin prompt text
is measured in usage as its own bucket and logged under
`ContextSource.plugins`.

## Storage

`kelivo.storage.get/set/delete` operates on a per-plugin JSON namespace:
512 keys, 64 KiB per value, 1 MiB total. Keys are strings that must not
contain NUL. Values must be JSON-compatible. Writes are serialized per
plugin and persisted atomically (temp file + rename).

## Network

`kelivo.http.fetch(url, {method, headers, body})` is **default-deny**.
The manifest must grant each origin:

```json
"httpPermissions": [
  { "origin": "https://api.example.com", "path": "/v1/*" }
]
```

- HTTPS only; origins carry no credentials, path, query, or fragment.
- `path` is an absolute path or a single trailing `*` wildcard
  (`/v1/*`). No grant means no request leaves the device.
- Hostnames resolve first; every resolved address must be public, and
  the connection is pinned to a resolved address with TLS SNI for the
  original host. Redirects (301/302/303/307/308) are followed manually,
  at most 3, re-validating the grant and address set on every hop;
  303 (and 301/302 for POST) downgrade to GET without a body.
- Methods: GET, HEAD, POST, PUT, PATCH, DELETE, OPTIONS. Request body
  at most 256 KiB; response body at most 1 MiB (streamed and counted).
  Only an allowlist of headers is forwarded (`accept`, `content-type`,
  `user-agent`, conditional headers, `range`, …), at most 32 headers.

## Security model

- Import validation is purely structural: bounded sizes, no traversal,
  no symlinks, no encrypted entries, CRC and declared-size cross-checks.
- Execution is isolated: disposable isolate + sandboxed QuickJS +
  native interrupt deadline + memory/stack limits. The only capabilities
  are the frozen host bridge (namespaced storage, permissioned HTTP).
- Tool calls need the same user approval as built-in tools.
- Plugin IDs are validated at every persistence boundary; installation
  directories are namespaced by ID.

Residual risks: QuickJS is a native dependency — a sandbox escape in
QuickJS-NG itself is out of scope for this slice; DNS rebinding between
resolution and connect is mitigated by address pinning, but a hostile
granted origin can still return arbitrary content (bounded by the
response cap); system prompts are author-controlled text, so a plugin
can spend the 24 KiB prompt budget.

## Provenance and existing-file rationale

Behavioral inspiration: the RikkaHub/SillyTavern Android fork
(`MiaoWuNYA/rikkahub-sillytavern-android`, branch `huadeng`). The
referenced commit only touches release signing; the plugin-host shape
(manifest + JS runtime + tool injection) is reimplemented here from
behavior, with no code copied — so no upstream notices beyond this
section are required. Kelivo-side reuse is structural: 
`ExtensionEntityStore` for persistence rows, `ToolHandlerService` /
`MessageGenerationService` for the single generation path,
`ContextSource`/usage buckets for measurement, and the archive-safety
precedent in `lib/core/services/skills/skill_archive.dart`.

## Deferred

WebViews and mini-apps, provider injection, arbitrary settings patches,
regexes, message actions, chat injections, other plugin stores,
general IPC, cross-device sync/backup of plugin state, and any
compatibility shim for other ecosystems.

## Tests

`test/core/services/plugins/` covers manifest validation, hostile
archives, the data store, HTTP permissioning/redirects/pinning, the
QuickJS runtime (including runaway scripts), snapshot determinism, and
host lifecycle/restart. `test/features/home/services/plugin_tool_dispatch_test.dart`
covers real dispatch through approvals;
`test/features/plugins/plugins_pane_test.dart` covers the responsive
UI at mobile and desktop widths.

## Debug build (side-by-side with production Kelivo)

`.github/workflows/build-debug-apk.yml` builds Android **debug** APKs
on manual trigger only (Actions tab → Build Debug APK → Run workflow).
The debug build type sets `applicationIdSuffix = ".dev"` in
`android/app/build.gradle.kts`, so the installed package is
`com.psyche.kelivo.dev` with launcher label `Kelivo Dev` — it installs
alongside production `com.psyche.kelivo` with no uninstall and fully
separate data. Download the per-ABI APK from the run's Artifacts
section. Caveats: the `psyche.kelivo://` OAuth callback scheme is
shared with production (the system chooser may appear), and debug
builds are slower/larger — they exist for testing, e.g. the plugin
host on a real device, not for daily use.
