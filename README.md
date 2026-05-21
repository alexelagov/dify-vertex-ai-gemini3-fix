# dify-vertex-ai-gemini3-fix

Unofficial patch for the [Dify](https://dify.ai) **Vertex AI** plugin that fixes
function calling (tool use) with **Gemini 3.x** models.

> ⚠️ **This is a temporary community fix.** Use only until the upstream PR is
> merged into [`langgenius/dify-official-plugins`](https://github.com/langgenius/dify-official-plugins).
> Tracking issue: **[#3098](https://github.com/langgenius/dify-official-plugins/issues/3098)**.

## The problem

With Vertex AI plugin **v0.0.53**, any tool call to a Gemini 3.x model
(`gemini-3-pro-preview`, `gemini-3-flash-preview`, `gemini-3.1-*-preview`, …)
fails with:

```
ClientError: 'message': '* GenerateContentRequest.tools[0].function_declaration missing field.\n',
             'status': 'INVALID_ARGUMENT'
```

The same tools work on Gemini 2.5 through this plugin, and on **all** Gemini
versions through the separate AI Studio "Gemini" plugin.

## The cause

The Vertex AI plugin built function declarations as **raw Python dicts**, while
the working Gemini (AI Studio) plugin uses **typed `google.genai` SDK objects**.
Two concrete consequences:

1. The SDK serializes raw dicts differently from typed objects, producing proto
   field names that Gemini 3.x rejects.
2. The Vertex AI plugin always sent `parameters={"type": "OBJECT", "properties": {}}`
   even for tools with no parameters. Gemini 3.x rejects empty OBJECT schemas;
   the gemini plugin omits `parameters` entirely in that case.

## The fix

[`gemini3-function-calling.patch`](./gemini3-function-calling.patch) rewrites
`_convert_tools_to_genai_tool` in `models/vertex_ai/models/llm/llm.py` to use
typed `types.FunctionDeclaration` / `types.Schema` objects, with full support
for nested OBJECT/ARRAY schemas (not just flat STRING properties like the
gemini plugin currently has). Empty parameter schemas are omitted.

Works for both Gemini 2.x and 3.x.

The patch also bumps the plugin version `0.0.53 → 0.0.54` so Dify recognizes
it as an upgrade.

## Build it yourself

You need `git`, `curl`, and ~200 MB of disk. `uv` and the Dify CLI are
downloaded automatically by the script.

```bash
git clone https://github.com/alexelagov/dify-vertex-ai-gemini3-fix.git
cd dify-vertex-ai-gemini3-fix
./build.sh
```

Output: `vertex_ai.difypkg` in the repo root, plus a printed SHA-256 checksum
you can publish/compare.

## Install in Dify

1. Open Dify → **Settings → Plugins → Install plugin → Install from local file**
2. Select the `vertex_ai.difypkg` you just built
3. Dify will detect it as an upgrade over `0.0.53` and replace the existing
   installation
4. **No model reconfiguration needed** — credentials carry over

### "Bad signature" error?

If you see `plugin verification has been enabled, and the plugin you want to
install has a bad signature`, your Dify deployment requires signed plugins.

You have two options:

**(A) Temporarily disable verification — quick but lowers security**

In `docker/.env` of your Dify install, set:

```env
FORCE_VERIFYING_SIGNATURE=false
ENFORCE_LANGGENIUS_PLUGIN_SIGNATURES=false
```

Then `docker compose down && docker compose up -d`. **Re-enable after install**
to avoid accepting unsigned plugins in the future.

**(B) Whitelist your own key — proper way**

Sign your build with `dify-plugin signature generate` + `dify-plugin signature sign`,
then add the public key to Dify via `THIRD_PARTY_SIGNATURE_VERIFICATION_PUBLIC_KEYS`.
See Dify docs for details.

## Trust model — read this

This repo distributes **source and a patch only** — no prebuilt `.difypkg`.
That's intentional:

- The full diff is right there in the patch file. It's ~150 lines, readable
  in a couple of minutes.
- `build.sh` clones the **official** upstream and applies the patch on your
  machine. The resulting binary is reproducible.
- You don't have to trust me — you only have to trust upstream LangGenius
  (which you already do, since you're running Dify) plus what you see in the
  patch.

Do **not** install random `.difypkg` files from the internet — Dify plugins
have access to your model credentials.

## Compatibility

Tested on:
- Dify 1.14.x (plugin_daemon 0.6.x)
- Upstream `dify-official-plugins` at `main` as of 2026-05-21
- macOS arm64 and Linux x86_64

If `./build.sh` reports `patch does not apply cleanly`, upstream has changed
since the patch was generated — please open an issue.

## Roadmap

- [ ] Submit upstream PR to `langgenius/dify-official-plugins`
- [ ] Track Gemini 3.1 GA (`gemini-3.1-flash-lite` preview is sunset 2026-05-25)
- [ ] Archive this repo once the upstream PR is merged and released

## License

Apache-2.0 — same as upstream `dify-official-plugins`. The patched code is a
derivative of LangGenius's plugin source.
