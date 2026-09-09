<#
.SYNOPSIS
    Builds a staged AI prompt chain for failure classification and diagnosis.

.DESCRIPTION
    Reads a normalized evidence bundle from Get-FailureEvidence.ps1 and writes
    a markdown file containing the audit -> classify -> reason -> recommend ->
    validate prompts, with bundle JSON already substituted.

    The assistant is expected to stop after each stage for human review.
    This script does not call an AI API.

.PARAMETER EvidencePath
    Path to a failure evidence JSON bundle. If omitted, the newest file in failure-bundles/ is used.

.PARAMETER FailureIndex
    Optional 0-based index when the bundle contains several failed tests. Default is all failures in one chain, with the first failure called out as primary.

.PARAMETER OutputPath
    Optional explicit output path for the generated prompts file.

.EXAMPLE
    .\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\failure-bundles\product-api-timeout.json
#>
[CmdletBinding()]
param(
    [string]$EvidencePath,

    [int]$FailureIndex = -1,

    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot '_Json.ps1')

function Read-JsonFile {
    param([string]$Path)
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    return $raw | ConvertFrom-Json
}

function Get-NoteProperty {
    param($Object, [string]$Name, $Default = $null)
    if ($null -eq $Object) { return $Default }
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.Name -eq $Name) { return $prop.Value }
    }
    return $Default
}

function ConvertTo-PrettyJson {
    param([object]$InputObject)
    return (ConvertTo-PlainJson -InputObject $InputObject)
}

function Get-EvidencePath {
    if ($EvidencePath) {
        if (-not (Test-Path -LiteralPath $EvidencePath)) {
            throw "Evidence file not found: $EvidencePath"
        }
        return (Resolve-Path -LiteralPath $EvidencePath).Path
    }

    $bundleDir = Join-Path $RepoRoot 'failure-bundles'
    if (-not (Test-Path -LiteralPath $bundleDir)) {
        throw @"
No evidence path supplied and failure-bundles/ does not exist.

Run:
  .\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-timeout -SaveToFile
"@
    }

    $latest = Get-ChildItem -LiteralPath $bundleDir -Filter *.json |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if (-not $latest) {
        throw "No JSON bundles found in $bundleDir. Run Get-FailureEvidence.ps1 -SaveToFile first."
    }
    return $latest.FullName
}

function Format-TrustSummary {
    param($Bundle)

    $trust = Get-NoteProperty -Object $Bundle -Name 'trust'
    $present = @((Get-NoteProperty -Object $trust -Name 'presentEvidence' -Default @()))
    $missing = @((Get-NoteProperty -Object $trust -Name 'missingEvidence' -Default @()))
    $score = Get-NoteProperty -Object $trust -Name 'evidenceScore' -Default 0
    $band = Get-NoteProperty -Object $trust -Name 'band' -Default 'unknown'
    $proceed = Get-NoteProperty -Object $trust -Name 'proceedToClassification' -Default $false

    $lines = @(
        "Evidence score: $score / 100 ($band)"
        "Proceed to classification: $proceed"
        "Human approval required: true"
        "Present: $($present -join ', ')"
        "Missing: $($missing -join ', ')"
        ""
        "Bands: high >= 80, medium >= 50, low < 50."
        "Low-scoring bundles should collect more evidence before classification."
    )
    return $lines -join "`r`n"
}

function Format-CorrelationSummary {
    param($Bundle)

    $correlation = Get-NoteProperty -Object $Bundle -Name 'correlation'
    $commit = Get-NoteProperty -Object $correlation -Name 'commit'
    $build = Get-NoteProperty -Object $correlation -Name 'build'
    $env = Get-NoteProperty -Object $correlation -Name 'environment'
    $deps = @((Get-NoteProperty -Object $correlation -Name 'dependencies' -Default @()))
    $changed = @((Get-NoteProperty -Object $correlation -Name 'changedFiles' -Default @()))

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('Test -> Build -> Commit -> Environment -> Dependency -> Failure')
    $lines.Add('')
    $lines.Add("Build: $(Get-NoteProperty -Object $build -Name 'id' -Default '(none)')  pipeline=$(Get-NoteProperty -Object $build -Name 'pipeline' -Default '(none)')")
    $lines.Add("Commit: $(Get-NoteProperty -Object $commit -Name 'sha' -Default '(none)')")
    $lines.Add("Subject: $(Get-NoteProperty -Object $commit -Name 'subject' -Default '(none)')")
    $lines.Add("Changed files: $($changed -join ', ')")
    $envKeys = New-Object System.Collections.ArrayList
    if ($env) {
        foreach ($prop in $env.PSObject.Properties) {
            if ($prop.MemberType -eq 'NoteProperty') { [void]$envKeys.Add($prop.Name) }
        }
    }
    $lines.Add("Environment keys: $($envKeys -join ', ')")
    if ($deps.Count -eq 0) {
        $lines.Add('Dependencies: (none listed)')
    }
    else {
        $lines.Add('Dependencies:')
        foreach ($dep in $deps) {
            $depName = Get-NoteProperty -Object $dep -Name 'name' -Default 'dependency'
            $depStatus = Get-NoteProperty -Object $dep -Name 'status' -Default ''
            $depReason = Get-NoteProperty -Object $dep -Name 'reason' -Default ''
            $lines.Add("  - $depName status=$depStatus $depReason")
        }
    }
    return ($lines -join "`r`n")
}

function Select-BundleSlice {
    param($Bundle, [int]$Index)

    $allFailures = @((Get-NoteProperty -Object $Bundle -Name 'failures' -Default @()))
    if ($allFailures.Count -eq 0) {
        throw 'Evidence bundle contains no failures.'
    }

    if ($Index -lt 0 -or $allFailures.Count -eq 1) {
        return $Bundle
    }

    if ($Index -ge $allFailures.Count) {
        throw "FailureIndex $Index is out of range. Bundle has $($allFailures.Count) failure(s)."
    }

    $slice = [PSCustomObject]@{
        schemaVersion = Get-NoteProperty -Object $Bundle -Name 'schemaVersion'
        id            = Get-NoteProperty -Object $Bundle -Name 'id'
        collectedAt   = Get-NoteProperty -Object $Bundle -Name 'collectedAt'
        sources       = Get-NoteProperty -Object $Bundle -Name 'sources'
        correlation   = Get-NoteProperty -Object $Bundle -Name 'correlation'
        history       = Get-NoteProperty -Object $Bundle -Name 'history'
        failures      = @($allFailures[$Index])
        trust         = Get-NoteProperty -Object $Bundle -Name 'trust'
    }
    return $slice
}

function Get-PromptTemplate {
    param([string]$StageTitle)
    $templatePath = Join-Path $RepoRoot 'prompts'
    $templatePath = Join-Path $templatePath 'failure-intelligence-prompts.md'
    if (-not (Test-Path -LiteralPath $templatePath)) {
        throw "Prompt template not found: $templatePath"
    }

    $content = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8
    $escapedTitle = [regex]::Escape($StageTitle)
    $pattern = '(?s)## ' + $escapedTitle + '\s*\r?\n\r?\n\*\*Goal:\*\*[^\r\n]*\r?\n\r?\n```\r?\n(.*?)\r?\n```'
    $match = [regex]::Match($content, $pattern)
    if (-not $match.Success) {
        throw "Could not extract prompt template for stage: $StageTitle"
    }
    return $match.Groups[1].Value.Trim()
}

function Expand-Prompt {
    param(
        [string]$Template,
        [string]$EvidenceJson,
        [string]$TrustSummary,
        [string]$CorrelationSummary
    )

    $result = $Template
    $result = $result.Replace('{{EVIDENCE_JSON}}', $EvidenceJson)
    $result = $result.Replace('{{TRUST_SUMMARY}}', $TrustSummary)
    $result = $result.Replace('{{CORRELATION_SUMMARY}}', $CorrelationSummary)
    $result = $result.Replace('{{STAGE_1_OUTPUT}}', '<paste Stage 1 assistant output here>')
    $result = $result.Replace('{{STAGE_2_OUTPUT}}', '<paste Stage 2 assistant output here>')
    $result = $result.Replace('{{STAGE_3_OUTPUT}}', '<paste Stage 3 assistant output here>')
    $result = $result.Replace('{{STAGE_4_OUTPUT}}', '<paste Stage 4 assistant output here>')
    return $result
}

# --- Main ---

$resolvedEvidence = Get-EvidencePath
$bundle = Read-JsonFile -Path $resolvedEvidence
$slice = Select-BundleSlice -Bundle $bundle -Index $FailureIndex
$evidenceJson = ConvertTo-PrettyJson -InputObject $slice
$trustSummary = Format-TrustSummary -Bundle $slice
$correlationSummary = Format-CorrelationSummary -Bundle $slice

$bundleId = Get-NoteProperty -Object $slice -Name 'id' -Default 'failure'
$failureCount = @((Get-NoteProperty -Object $slice -Name 'failures' -Default @())).Count

$stages = @(
    @{ Title = 'Stage 1 - Audit evidence'; TemplateKey = 'Stage 1 - Audit evidence' }
    @{ Title = 'Stage 2 - Classify'; TemplateKey = 'Stage 2 - Classify' }
    @{ Title = 'Stage 3 - Reason'; TemplateKey = 'Stage 3 - Reason' }
    @{ Title = 'Stage 4 - Recommend'; TemplateKey = 'Stage 4 - Recommend' }
    @{ Title = 'Stage 5 - Validate'; TemplateKey = 'Stage 5 - Validate' }
)

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("# Failure Intelligence Prompt Chain: $bundleId")
[void]$sb.AppendLine()
[void]$sb.AppendLine("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
[void]$sb.AppendLine("Evidence source: $resolvedEvidence")
[void]$sb.AppendLine("Failures in this chain: $failureCount")
[void]$sb.AppendLine()
[void]$sb.AppendLine('Send each prompt below to your AI assistant **in order**, reviewing output before proceeding.')
[void]$sb.AppendLine('AI suggests. The engineer reviews. The engineer approves. Only then should a system act.')
[void]$sb.AppendLine()
[void]$sb.AppendLine('---')
[void]$sb.AppendLine()
[void]$sb.AppendLine('# Trust summary (reference)')
[void]$sb.AppendLine()
[void]$sb.AppendLine('```')
[void]$sb.AppendLine($trustSummary)
[void]$sb.AppendLine('```')
[void]$sb.AppendLine()
[void]$sb.AppendLine('# Correlation (reference)')
[void]$sb.AppendLine()
[void]$sb.AppendLine('```')
[void]$sb.AppendLine($correlationSummary)
[void]$sb.AppendLine('```')
[void]$sb.AppendLine()
[void]$sb.AppendLine('---')
[void]$sb.AppendLine()

$promptIndex = 1
foreach ($stage in $stages) {
    $template = Get-PromptTemplate -StageTitle $stage.TemplateKey
    $prompt = Expand-Prompt -Template $template -EvidenceJson $evidenceJson -TrustSummary $trustSummary -CorrelationSummary $correlationSummary

    [void]$sb.AppendLine("## PROMPT $promptIndex - $($stage.Title)")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine($prompt)
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine()
    $promptIndex++
}

$outputContent = $sb.ToString()

if ($OutputPath) {
    $targetPath = $OutputPath
}
else {
    $outputDir = Join-Path $RepoRoot 'ai-prompts'
    if (-not (Test-Path -LiteralPath $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }
    $fileName = ($bundleId.ToLower() -replace '[^a-z0-9\-]', '-') + '-prompts.md'
    $targetPath = Join-Path $outputDir $fileName
}

$parent = Split-Path $targetPath -Parent
if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
}

$fullTarget = $targetPath
if (-not [IO.Path]::IsPathRooted($fullTarget)) {
    $fullTarget = Join-Path (Get-Location).Path $fullTarget
}

$utf8 = New-Object System.Text.UTF8Encoding $false
[IO.File]::WriteAllText($fullTarget, $outputContent, $utf8)
Write-Host "Saved prompt chain to $fullTarget"
Write-Host "Bundle: $bundleId  Failures: $failureCount"
