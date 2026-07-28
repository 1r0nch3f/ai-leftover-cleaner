<#
.SYNOPSIS
    AI Model / Local-LLM Leftover Cleaner - a "DDU for local AI tools".

.DESCRIPTION
    Display Driver Uninstaller (DDU) scans your system for every trace a GPU driver
    left behind and removes it, even after you've already uninstalled the driver
    the normal way. This script does the same job for local AI apps (Ollama, LM
    Studio, GPT4All, Jan, text-generation-webui, ComfyUI, Automatic1111, koboldcpp,
    LocalAI, Pinokio, AnythingLLM, Msty, etc.) and for the model weight files they
    download, which routinely survive a normal uninstall because installers only
    remove the app itself - not the multi-GB model cache it downloaded separately.

    It runs in three passes:
      1. KNOWN APP FOLDERS  - a curated list of cache/config/model directories used
         by the most common local-AI tools.
      2. STRAY MODEL FILES  - a generic filesystem scan for large model-weight files
         by extension (.gguf .ggml .safetensors .ckpt .pth .onnx .bin), above a
         minimum size threshold, so normal small .bin files aren't flagged as noise.
      3. ORPHANED REGISTRY ENTRIES - Windows "Add/Remove Programs" uninstall keys
         whose target program no longer exists on disk (informational only - this
         script never edits the registry for you).

    DEFAULT BEHAVIOR IS READ-ONLY. Nothing is deleted unless you pass -Clean, and
    even then you're asked to confirm before each category is removed. Deleted
    items go to the Recycle Bin unless you also pass -Permanent.

.PARAMETER Clean
    Actually remove what was found (after confirmation). Without this switch the
    script only scans and writes a report.

.PARAMETER Permanent
    Used together with -Clean. Skips the Recycle Bin and deletes for good.

.PARAMETER MinModelFileSizeMB
    Minimum size (in MB) for a file to be flagged in the stray model file scan.
    Default 200 MB, since real model weights are almost always larger than this
    and smaller .bin/.onnx files are usually unrelated to AI models.

.PARAMETER IncludeDrives
    Extra drive roots to scan for stray model files, e.g. -IncludeDrives D:\,E:\
    By default only the user profile, Program Files, Program Files (x86), and
    ProgramData are scanned (where local AI tools almost always live).

.PARAMETER ReportPath
    Where to save the CSV scan report. Defaults to the Desktop.

.EXAMPLE
    .\AI-Leftover-Cleaner.ps1
    Scan only. Prints a summary and writes a CSV report. Deletes nothing.

.EXAMPLE
    .\AI-Leftover-Cleaner.ps1 -Clean
    Scan, then interactively confirm and remove found items (sent to Recycle Bin).

.EXAMPLE
    .\AI-Leftover-Cleaner.ps1 -Clean -Permanent -IncludeDrives D:\
    Scan the D: drive too, and permanently delete confirmed items.
#>

[CmdletBinding()]
param(
    [switch]$Clean,
    [switch]$Permanent,
    [int]$MinModelFileSizeMB = 200,
    [string[]]$IncludeDrives = @(),
    [string]$ReportPath = "$env:USERPROFILE\Desktop\AI-Leftover-Scan-$(Get-Date -Format yyyyMMdd-HHmmss).csv"
)

$ErrorActionPreference = 'SilentlyContinue'

function Write-Section($title) {
    Write-Host ""
    Write-Host "==== $title ====" -ForegroundColor Cyan
}

function Get-FolderSizeMB($path) {
    if (-not (Test-Path $path)) { return 0 }
    $bytes = (Get-ChildItem -Path $path -Recurse -File -Force -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum).Sum
    if (-not $bytes) { return 0 }
    [math]::Round($bytes / 1MB, 1)
}

function Move-ToRecycleBinSafe($path, [bool]$isDir) {
    Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction SilentlyContinue
    try {
        if ($isDir) {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(
                $path, 'OnlyErrorDialogs', 'SendToRecycleBin')
        } else {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(
                $path, 'OnlyErrorDialogs', 'SendToRecycleBin')
        }
        return $true
    } catch {
        return $false
    }
}

function Remove-Item-Safe($path, [bool]$isDir) {
    try {
        if ($isDir) {
            Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
        } else {
            Remove-Item -LiteralPath $path -Force -ErrorAction Stop
        }
        return $true
    } catch {
        return $false
    }
}

function Remove-TargetItem($path, [bool]$isDir) {
    if ($Permanent) {
        return (Remove-Item-Safe $path $isDir)
    } else {
        return (Move-ToRecycleBinSafe $path $isDir)
    }
}

# ---------------------------------------------------------------------------
# 1. KNOWN APP FOLDERS
# ---------------------------------------------------------------------------

$KnownAppPaths = @(
    # Ollama
    @{App='Ollama';   Path="$env:USERPROFILE\.ollama"}
    @{App='Ollama';   Path="$env:LOCALAPPDATA\Ollama"}
    @{App='Ollama';   Path="$env:LOCALAPPDATA\Programs\Ollama"}
    @{App='Ollama';   Path="$env:APPDATA\Ollama"}

    # LM Studio
    @{App='LM Studio'; Path="$env:USERPROFILE\.cache\lm-studio"}
    @{App='LM Studio'; Path="$env:USERPROFILE\.lmstudio"}
    @{App='LM Studio'; Path="$env:LOCALAPPDATA\LM-Studio"}
    @{App='LM Studio'; Path="$env:LOCALAPPDATA\Programs\LM Studio"}
    @{App='LM Studio'; Path="$env:APPDATA\LM Studio"}

    # GPT4All
    @{App='GPT4All'; Path="$env:USERPROFILE\.cache\gpt4all"}
    @{App='GPT4All'; Path="$env:LOCALAPPDATA\nomic.ai"}
    @{App='GPT4All'; Path="$env:APPDATA\nomic.ai"}
    @{App='GPT4All'; Path="$env:LOCALAPPDATA\Programs\gpt4all"}

    # Jan.ai
    @{App='Jan'; Path="$env:USERPROFILE\.jan"}
    @{App='Jan'; Path="$env:APPDATA\Jan"}
    @{App='Jan'; Path="$env:LOCALAPPDATA\Programs\Jan"}

    # Hugging Face cache (shared by transformers/diffusers/many local tools)
    @{App='Hugging Face cache'; Path="$env:USERPROFILE\.cache\huggingface"}

    # PyTorch hub cache
    @{App='Torch cache'; Path="$env:USERPROFILE\.cache\torch"}

    # Whisper / faster-whisper
    @{App='Whisper cache'; Path="$env:USERPROFILE\.cache\whisper"}

    # text-generation-webui (oobabooga)
    @{App='text-generation-webui'; Path="$env:USERPROFILE\text-generation-webui"}
    @{App='text-generation-webui'; Path="$env:USERPROFILE\Documents\text-generation-webui"}

    # koboldcpp
    @{App='koboldcpp'; Path="$env:USERPROFILE\koboldcpp"}

    # ComfyUI
    @{App='ComfyUI'; Path="$env:USERPROFILE\ComfyUI"}
    @{App='ComfyUI'; Path="$env:USERPROFILE\Documents\ComfyUI"}

    # Automatic1111 / stable-diffusion-webui
    @{App='stable-diffusion-webui'; Path="$env:USERPROFILE\stable-diffusion-webui"}
    @{App='stable-diffusion-webui'; Path="$env:USERPROFILE\Documents\stable-diffusion-webui"}

    # Fooocus
    @{App='Fooocus'; Path="$env:USERPROFILE\Fooocus"}

    # LocalAI
    @{App='LocalAI'; Path="$env:USERPROFILE\.localai"}

    # llama.cpp (common manual-install convention)
    @{App='llama.cpp'; Path="$env:USERPROFILE\llama.cpp\models"}

    # AnythingLLM
    @{App='AnythingLLM'; Path="$env:APPDATA\anythingllm-desktop"}
    @{App='AnythingLLM'; Path="$env:LOCALAPPDATA\Programs\anythingllm-desktop"}

    # Msty
    @{App='Msty'; Path="$env:APPDATA\Msty"}
    @{App='Msty'; Path="$env:LOCALAPPDATA\Programs\Msty"}

    # Pinokio (installs/manages many local AI apps)
    @{App='Pinokio'; Path="$env:USERPROFILE\pinokio"}
    @{App='Pinokio'; Path="$env:LOCALAPPDATA\Programs\pinokio"}

    # Backyard AI / Faraday
    @{App='Backyard AI'; Path="$env:LOCALAPPDATA\Faraday"}

    # Ollama-adjacent: llamafile
    @{App='llamafile'; Path="$env:USERPROFILE\.llamafile"}
)

Write-Section "Scanning known local-AI app folders"

$foundFolders = @()
foreach ($entry in $KnownAppPaths) {
    if (Test-Path $entry.Path) {
        $sizeMB = Get-FolderSizeMB $entry.Path
        if ($sizeMB -gt 0 -or (Get-ChildItem $entry.Path -Force -ErrorAction SilentlyContinue)) {
            $foundFolders += [PSCustomObject]@{
                Category = 'Known App Folder'
                App      = $entry.App
                Path     = $entry.Path
                SizeMB   = $sizeMB
            }
            Write-Host ("  [{0,8:N0} MB] {1,-22} {2}" -f $sizeMB, $entry.App, $entry.Path)
        }
    }
}
if ($foundFolders.Count -eq 0) { Write-Host "  Nothing found." -ForegroundColor DarkGray }

# ---------------------------------------------------------------------------
# 2. STRAY MODEL WEIGHT FILES (generic scan by extension + size threshold)
# ---------------------------------------------------------------------------

Write-Section "Scanning for stray model-weight files (>$MinModelFileSizeMB MB)"

$ModelExtensions = @('*.gguf', '*.ggml', '*.safetensors', '*.ckpt', '*.pth', '*.onnx', '*.bin')

$ScanRoots = @(
    $env:USERPROFILE,
    $env:ProgramFiles,
    ${env:ProgramFiles(x86)},
    $env:ProgramData
) + $IncludeDrives | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique

# Skip these - already covered above, or noisy/irrelevant, or risky to touch
$ExcludeFragments = @(
    '\Windows\', '\WindowsApps\', '\Microsoft\Windows\', '\$Recycle.Bin\',
    '\AppData\Local\Packages\', '\AppData\Local\Temp\'
)

$foundFiles = @()
foreach ($root in $ScanRoots) {
    foreach ($ext in $ModelExtensions) {
        Get-ChildItem -Path $root -Filter $ext -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object {
                $skip = $false
                foreach ($frag in $ExcludeFragments) { if ($_.FullName -like "*$frag*") { $skip = $true; break } }
                -not $skip -and ($_.Length / 1MB) -ge $MinModelFileSizeMB
            } |
            ForEach-Object {
                $sizeMB = [math]::Round($_.Length / 1MB, 1)
                $foundFiles += [PSCustomObject]@{
                    Category = 'Stray Model File'
                    App      = 'Unknown / manual install'
                    Path     = $_.FullName
                    SizeMB   = $sizeMB
                }
                Write-Host ("  [{0,8:N0} MB] {1}" -f $sizeMB, $_.FullName)
            }
    }
}
if ($foundFiles.Count -eq 0) { Write-Host "  Nothing found." -ForegroundColor DarkGray }

# ---------------------------------------------------------------------------
# 3. ORPHANED UNINSTALL REGISTRY ENTRIES (report only, never auto-edited)
# ---------------------------------------------------------------------------

Write-Section "Checking for orphaned uninstall registry entries (report only)"

$UninstallKeys = @(
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

$AiNameHints = @('ollama','lm studio','lmstudio','gpt4all','jan','koboldcpp','comfyui',
    'stable diffusion','automatic1111','fooocus','localai','anythingllm','msty','pinokio',
    'text-generation-webui','oobabooga','llamafile','faraday','backyard')

$orphanedRegistry = @()
foreach ($keyPath in $UninstallKeys) {
    Get-ItemProperty -Path $keyPath -ErrorAction SilentlyContinue | ForEach-Object {
        $name = $_.DisplayName
        if (-not $name) { return }
        $matchesAi = $AiNameHints | Where-Object { $name.ToLower() -like "*$_*" }
        if ($matchesAi) {
            $installLoc = $_.InstallLocation
            $uninstallStr = $_.UninstallString
            $targetMissing = $true
            if ($installLoc -and (Test-Path $installLoc)) { $targetMissing = $false }
            if ($targetMissing) {
                $orphanedRegistry += [PSCustomObject]@{
                    Category = 'Orphaned Registry Entry'
                    App      = $name
                    Path     = $_.PSPath
                    SizeMB   = 0
                }
                Write-Host ("  {0}  ->  {1}" -f $name, $_.PSPath) -ForegroundColor Yellow
            }
        }
    }
}
if ($orphanedRegistry.Count -eq 0) { Write-Host "  Nothing found." -ForegroundColor DarkGray }

# ---------------------------------------------------------------------------
# SUMMARY + REPORT
# ---------------------------------------------------------------------------

$all = $foundFolders + $foundFiles + $orphanedRegistry
$totalMB = ($foundFolders.SizeMB | Measure-Object -Sum).Sum + ($foundFiles.SizeMB | Measure-Object -Sum).Sum

Write-Section "Summary"
Write-Host ("  Known app folders found : {0}" -f $foundFolders.Count)
Write-Host ("  Stray model files found : {0}" -f $foundFiles.Count)
Write-Host ("  Orphaned registry keys  : {0}" -f $orphanedRegistry.Count)
Write-Host ("  Total reclaimable space : {0:N1} GB" -f ($totalMB / 1024))

if ($all.Count -gt 0) {
    $all | Export-Csv -Path $ReportPath -NoTypeInformation -Encoding UTF8
    Write-Host ""
    Write-Host "  Report saved to: $ReportPath" -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "  System looks clean - no leftovers detected." -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# CLEAN (only if -Clean was passed)
# ---------------------------------------------------------------------------

if (-not $Clean) {
    Write-Host ""
    Write-Host "This was a dry run. Re-run with -Clean to remove what was found (you'll be asked to confirm each item)." -ForegroundColor Cyan
    return
}

if ($all.Count -eq 0) { return }

Write-Section "Cleanup"
$destinationNote = if ($Permanent) { "PERMANENTLY DELETED" } else { "sent to Recycle Bin" }
Write-Host "Items you confirm will be $destinationNote." -ForegroundColor Yellow
Write-Host ""

foreach ($item in ($foundFolders + $foundFiles)) {
    $answer = Read-Host "Remove [$($item.Category)] $($item.App) - $($item.Path) ($($item.SizeMB) MB)? (y/N)"
    if ($answer -match '^[Yy]') {
        $isDir = Test-Path $item.Path -PathType Container
        $ok = Remove-TargetItem -path $item.Path -isDir $isDir
        if ($ok) {
            Write-Host "  Removed." -ForegroundColor Green
        } else {
            Write-Host "  Failed to remove (in use, or needs admin rights). Try running this script as Administrator." -ForegroundColor Red
        }
    }
}

if ($orphanedRegistry.Count -gt 0) {
    Write-Host ""
    Write-Host "Orphaned registry entries were found but are NOT auto-removed for safety." -ForegroundColor Yellow
    Write-Host "Review them in the CSV report and remove manually via regedit if desired:"
    Write-Host "  $ReportPath"
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan
