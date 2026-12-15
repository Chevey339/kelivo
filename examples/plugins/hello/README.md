# Hello example plugin

Minimal Kelivo plugin used in `docs/plugins.md`. It declares one tool,
persists through namespaced storage, and reads its `prefix` setting.

Package it as a ZIP with `manifest.json` at the root and `lib/main.js`

```zip
hello.zip
├── manifest.json
└── lib/
    └── main.js
```

Then import it in Settings → General → Plugins. It installs disabled;
enable it before the `greet` tool is advertised.

The storage call namespaces automatically under this plugin ID, so the
example never touches another plugin's data. No network permission is
declared, so `kelivo.http.fetch` is denied by default.

See `docs/plugins.md` for the full manifest contract, limits, and
security model.
