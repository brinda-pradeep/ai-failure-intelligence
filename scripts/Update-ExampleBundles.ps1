<#
.SYNOPSIS
    Regenerates the committed example bundles and prompt chains.

.DESCRIPTION
    Reads examples/manifest.json and writes failure-bundles/{name}.json plus
    ai-prompts/{name}-prompts.md. Timestamps come from the manifest so the
    fixtures stay stable. Also refreshes examples/sample-failure-evidence.json
    from the product-api-500 bundle.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
$manifestPath = Join-Path (Join-Path $RepoRoot 'examples') 'manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$collector = Join-Path $PSScriptRoot 'Get-FailureEvidence.ps1'
$prompts = Join-Path $PSScriptRoot 'Generate-DiagnosticPrompts.ps1'
$history = Join-Path (Join-Path (Join-Path $RepoRoot 'examples') 'history') 'similar-failures.json'

Push-Location $RepoRoot
try {
    foreach ($example in @($manifest)) {
        $name = [string]$example.name
        $artifact = Join-Path (Join-Path $RepoRoot 'examples') $name
        & $collector -ArtifactPath $artifact -HistoryPath $history -CollectedAt ([string]$example.collectedAt) -SaveToFile
        $bundle = Join-Path (Join-Path $RepoRoot 'failure-bundles') ($name + '.json')
        & $prompts -EvidencePath $bundle
    }

    $sampleSource = Join-Path (Join-Path $RepoRoot 'failure-bundles') 'product-api-500.json'
    $sampleTarget = Join-Path (Join-Path $RepoRoot 'examples') 'sample-failure-evidence.json'
    $sampleText = [System.IO.File]::ReadAllText($sampleSource)
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($sampleTarget, $sampleText, $utf8)
}
finally {
    Pop-Location
}
