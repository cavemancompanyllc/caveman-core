<#
Runs a queue of task briefs through Claude Code on a local Ollama model, with no Claude usage.
Each brief gets a fresh session in a separate git worktree and, if it changed files, one commit there.
Nothing is pushed, and the main checkout is never touched.

  pwsh -NoProfile -File run-queue.ps1 -Worktree E:\projects\myrepo-local

Briefs are the NN-name.md files next to this script. Extra allowed tools go in allowedtools.txt,
one per line, e.g.  Bash(python -m pytest *)
#>
param(
    [Parameter(Mandatory)][string]$Worktree,
    [string]$Model = 'qwen3-coder-64k',
    [int]$MaxTurns = 60
)
$ErrorActionPreference = 'Stop'
$queue = $PSScriptRoot
$OutputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$gitDir = git -C $Worktree rev-parse --absolute-git-dir
if ($LASTEXITCODE) { throw "$Worktree is not a git worktree" }
if ($gitDir -notmatch '[\\/]worktrees[\\/]') { throw "$Worktree is a main checkout; use a separate worktree (git worktree add --detach)" }
if (git -C $Worktree status --porcelain) { throw "$Worktree has uncommitted changes; review or commit them first" }
ollama show $Model *> $null
if ($LASTEXITCODE) { throw "Ollama has no model named $Model" }

$briefs = @(Get-ChildItem $queue -Filter '*.md' | Where-Object Name -match '^\d+-' | Sort-Object Name)
if (-not $briefs) { Write-Host 'No briefs in the queue.'; return }
$lock = Join-Path $queue 'running.txt'   # holds this runner's process ID while the queue is being worked
if (Test-Path $lock) {
    $other = Get-Process -Id ([int](Get-Content $lock -TotalCount 1)) -ErrorAction SilentlyContinue
    if ($other -and $other.ProcessName -eq 'pwsh') { throw "The queue is already running (process $($other.Id))" }
}
Set-Content $lock $PID
foreach ($d in 'done', 'failed', 'logs') { New-Item -ItemType Directory -Force (Join-Path $queue $d) | Out-Null }

$allowFile = Join-Path $queue 'allowedtools.txt'
$allow = @(if (Test-Path $allowFile) { Get-Content $allowFile | Where-Object { $_.Trim() -and $_ -notmatch '^\s*#' } })
$flags = @('-p', '--permission-mode', 'acceptEdits', '--strict-mcp-config', '--max-turns', $MaxTurns,
    '--output-format', 'json', '--disallowedTools', 'Agent,Workflow,Bash(git commit *),Bash(git push *)')
if ($allow) { $flags += @('--allowedTools', ($allow -join ',')) }

$env:CLAUDE_CODE_DISABLE_AUTO_MEMORY = '1'   # a local model must not write to Claude's memory
Push-Location $Worktree
try {
    foreach ($b in $briefs) {
        Write-Host "$(Get-Date -Format HH:mm:ss) $($b.Name) ..."
        $log = Join-Path $queue "logs/$($b.BaseName).json"
        Get-Content $b.FullName -Raw | ollama launch claude --model $Model --yes -- @flags > $log 2> "$log.err"
        $code = $LASTEXITCODE
        $result = try { Get-Content $log -Raw | ConvertFrom-Json } catch { $null }
        $ok = $code -eq 0 -and $result -and -not $result.is_error
        $state = if ($ok) { 'done' } else { 'failed' }

        $sha = 'no changes'
        if (git status --porcelain) {
            git add -A
            git commit -q -m "local-model($state): $($b.BaseName)"
            if ($LASTEXITCODE) { throw "commit failed for $($b.Name); stopping so briefs don't mix" }
            $sha = git rev-parse --short HEAD
        }
        Move-Item $b.FullName (Join-Path $queue $state) -Force
        $line = "$(Get-Date -Format s) | $($b.Name) | $state | $sha | denied: $(@($result.permission_denials).Where({ $_ }).Count)"
        Add-Content (Join-Path $queue 'results.txt') $line
        Write-Host $line
    }
} finally {
    Pop-Location
    Remove-Item $lock -ErrorAction SilentlyContinue
}
Write-Host "Finished. Results are unreviewed: ask Claude to review the local queue."
