# AI Leftover Cleaner

A **[DDU](https://www.wagnardsoft.com/)-style cleaner for local AI tools.**

DDU (Display Driver Uninstaller) is the go-to tool for wiping out every trace a
GPU driver leaves behind, even after a normal uninstall. There isn't an
equivalent for local AI apps — Ollama, LM Studio, GPT4All, ComfyUI,
Automatic1111, text-generation-webui, and friends all download gigabytes of
model weights into cache folders that a normal uninstall never touches. Remove
the app, and the multi-GB leftovers just sit there.

This is a single PowerShell script that finds and (optionally) removes them.

## What it does

Three passes, in order:

1. **Known app folders** — a curated list of cache/config/model directories
   used by the most common local-AI tools (Ollama, LM Studio, GPT4All, Jan,
   text-generation-webui, ComfyUI, Automatic1111, koboldcpp, LocalAI, Pinokio,
   AnythingLLM, Msty, Fooocus, Faraday/Backyard AI, llamafile, and the shared
   Hugging Face / PyTorch / Whisper caches).
2. **Stray model files** — a generic filesystem scan for large model-weight
   files by extension (`.gguf`, `.ggml`, `.safetensors`, `.ckpt`, `.pth`,
   `.onnx`, `.bin`) above a minimum size threshold (200 MB by default), to
   catch manually-downloaded models that known-folder scanning would miss.
3. **Orphaned registry entries** — Windows "Add/Remove Programs" uninstall
   keys pointing at AI tools whose install folder no longer exists. Reported
   only; this script never edits the registry for you.

**Default behavior is read-only.** Running the script with no flags only
scans and writes a CSV report — nothing is deleted. Pass `-Clean` to remove
items, and you'll be asked to confirm each one individually. Removed items go
to the Recycle Bin unless you also pass `-Permanent`.

## Usage

```powershell
# Scan only (recommended first run) — writes a report to your Desktop
.\AI-Leftover-Cleaner.ps1

# Scan, then interactively confirm and remove (Recycle Bin)
.\AI-Leftover-Cleaner.ps1 -Clean

# Also scan another drive, and delete permanently instead of using the Recycle Bin
.\AI-Leftover-Cleaner.ps1 -Clean -Permanent -IncludeDrives D:\

# Lower the size threshold for the stray-model-file scan (default 200 MB)
.\AI-Leftover-Cleaner.ps1 -MinModelFileSizeMB 50
```

Run PowerShell **as Administrator** for the best results — some install
locations under `Program Files` require elevated permissions to remove.

If script execution is blocked, run once per session:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `-Clean` | off | Actually remove found items (after per-item confirmation) |
| `-Permanent` | off | Used with `-Clean`; skips the Recycle Bin |
| `-MinModelFileSizeMB` | `200` | Minimum size for a file to be flagged in the stray-file scan |
| `-IncludeDrives` | none | Extra drive roots to scan, e.g. `-IncludeDrives D:\,E:\` |
| `-ReportPath` | Desktop | Where to save the CSV scan report |

## Safety notes

- Nothing is deleted without `-Clean`, and nothing is deleted without a
  per-item confirmation prompt.
- Deleted items go to the Recycle Bin by default — you can restore them if
  the scan flagged something you actually wanted to keep.
- Registry entries are reported, never modified automatically.
- The stray-file scan only touches your user profile, Program Files, and
  ProgramData by default. It will not silently sweep an entire drive unless
  you explicitly pass it with `-IncludeDrives`.

## Known apps covered

Ollama, LM Studio, GPT4All, Jan, Hugging Face cache, PyTorch hub cache,
Whisper cache, text-generation-webui (oobabooga), koboldcpp, ComfyUI,
Automatic1111 / stable-diffusion-webui, Fooocus, LocalAI, llama.cpp,
AnythingLLM, Msty, Pinokio, Faraday / Backyard AI, llamafile.

Missing your tool? Open a PR — see [Contributing](#contributing) below.

## Contributing

The tool list lives in the `$KnownAppPaths` array near the top of the script.
Adding a new app is just adding an entry:

```powershell
@{App='YourApp'; Path="$env:LOCALAPPDATA\YourApp"}
```

PRs welcome for new app paths, additional model file extensions, macOS/Linux
ports, or bug fixes.

## Disclaimer

Use at your own risk. Always review the dry-run report before running with
`-Clean`. This project is not affiliated with Wagnard's Display Driver
Uninstaller — it's just built in the same spirit.

## License

MIT — see [LICENSE](LICENSE).
