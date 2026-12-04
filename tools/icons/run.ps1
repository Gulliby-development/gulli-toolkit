# Generates every module icon with Codex into $Out (one attempt each). Usage:
#   pwsh tools/icons/run.ps1 -Out D:\auto-pilot\gulli-icons [-Keys toolkit,mail]
param([string]$Out = "out", [string[]]$Keys = @())
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Resolve-Path (Join-Path $root "..\..")
$prompt = (Get-Content (Join-Path $root "PROMPT.md") -Raw)
$tpl = ($prompt -split "## Prompt")[1].Trim()
$list = Get-Content (Join-Path $root "emblems.json") -Raw | ConvertFrom-Json
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Out = Resolve-Path $Out
foreach ($e in $list) {
  if ($Keys.Count -gt 0 -and $Keys -notcontains $e.key) { continue }
  $file = "$($e.key).png"
  if (Test-Path (Join-Path $Out $file)) { Write-Host "skip $file"; continue }
  $text = $tpl.Replace("EMBLEM", $e.emblem)
  $head = "Use your image generation tool to create exactly one image, then copy the resulting PNG into the current directory as $file. Do not create or modify any other file. Do not draw it with code; use the image generation tool. Make one attempt only."
  if ($e.ref) {
    $ref = Join-Path $repo $e.ref
    $head += " The attached image is this addon's large painted art. Keep its subject and palette, but simplify it as described below."
  } else {
    $ref = Join-Path $root "style-ref.png"
    $head += " The attached image is a style reference from the same addon family: match its painting style and warm palette, but draw the new subject described below."
  }
  Push-Location $Out
  # The prompt goes before -i, which takes several files.
  codex exec --sandbox workspace-write --skip-git-repo-check "$head`n`n$text" -i $ref
  Pop-Location
  Write-Host "done $file"
}
