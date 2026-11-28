<#
.SYNOPSIS
    Builds a staged AI prompt chain for failure classification and diagnosis.

.DESCRIPTION
    Reads a normalized evidence bundle from Get-FailureEvidence.ps1 and writes
    a markdown file containing the audit, classify, reason, recommend, and
    validate prompts. The evidence JSON is included in Stage 1 only.

    Pass -Stage1Path through -Stage4Path to embed an approved stage instead of
    a paste placeholder. Refuses to write prompts when the evidence score is
    below the classification gate unless -Force is set.

    This script does not call an AI API.

.PARAMETER EvidencePath
    Path to a failure evidence JSON bundle. If omitted, the newest file in failure-bundles/ is used.

.PARAMETER FailureIndex
    Optional 0-based index when the bundle contains several failed tests. Default is all failures in one chain.

.PARAMETER OutputPath
    Optional explicit output path for the generated prompts file.

.PARAMETER Stage1Path
    Approved Stage 1 audit text to embed in later prompts.

.PARAMETER Stage2Path
    Approved Stage 2 classification text.

.PARAMETER Stage3Path
    Approved Stage 3 reasoning text.

.PARAMETER Stage4Path
    Approved Stage 4 recommendation text.

.PARAMETER Force
    Generate prompts even when trust.proceedToClassification is false.

.EXAMPLE
    .\scripts\Generate-DiagnosticPrompts.ps1 -EvidencePath .\failure-bundles\product-api-500.json
#>
[CmdletBinding()]
param(
    [string]$EvidencePath,

    [int]$FailureIndex = -1,

    [string]$OutputPath,

    [string]$Stage1Path,

    [string]$Stage2Path,

    [string]$Stage3Path,

    [string]$Stage4Path,

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot '_Json.ps1')
. (Join-Path $PSScriptRoot '_Common.ps1')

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
  .\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-500 -HistoryPath .\examples\history\similar-failures.json -SaveToFile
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

function Format-BoolText {
    param($Value)
    if ($Value -eq $true) { return 'true' }
    return 'false'
}

function Format-ListText {
    param($Values)
    $items = @($Values)
    if ($items.Count -eq 0) { return '(none)' }
    return ($items -join ', ')
}

function Format-TrustSummary {
    param($Bundle)

    $trust = Get-Field -Object $Bundle -Name 'trust'
    $present = @(Get-FieldList -Object $trust -Name 'presentEvidence')
    $missing = @(Get-FieldList -Object $trust -Name 'missingEvidence')
    $notApplicable = @(Get-FieldList -Object $trust -Name 'notApplicableEvidence')
    $score = Get-Field -Object $trust -Name 'evidenceScore' -Default 0
    $band = Get-Field -Object $trust -Name 'band' -Default 'unknown'
    $proceed = Get-Field -Object $trust -Name 'proceedToClassification' -Default $false
    $similar = Get-Field -Object $trust -Name 'similarFailureCount' -Default 0
    $consulted = Get-Field -Object $Bundle -Name 'historyConsulted' -Default $false

    $lines = @(
        "Evidence score: $score / 100 ($band)"
        "Proceed to classification: $(Format-BoolText $proceed)"
        "Human approval required: true"
        "Present: $(Format-ListText $present)"
        "Missing: $(Format-ListText $missing)"
        "Not applicable: $(Format-ListText $notApplicable)"
        "History consulted: $(Format-BoolText $consulted)"
        "Similar prior failures: $similar"
        ""
        "Bands: high >= 80, medium >= 50, low < 50."
        "The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure."
        "Low-scoring bundles should collect more evidence before classification."
    )
    return ($lines -join "`n")
}

function Format-CorrelationSummary {
    param($Bundle)

    $correlation = Get-Field -Object $Bundle -Name 'correlation'
    $commit = Get-Field -Object $correlation -Name 'commit'
    $build = Get-Field -Object $correlation -Name 'build'
    $env = Get-Field -Object $correlation -Name 'environment'
    $deps = @(Get-FieldList -Object $correlation -Name 'dependencies')
    $changed = @(Get-FieldList -Object $correlation -Name 'changedFiles')

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('Test -> Build -> Commit -> Environment -> Dependency -> Failure')
    $lines.Add('')
    $lines.Add("Build: $(Get-Field -Object $build -Name 'id' -Default '(none)')  pipeline=$(Get-Field -Object $build -Name 'pipeline' -Default '(none)')")
    $lines.Add("Commit: $(Get-Field -Object $commit -Name 'sha' -Default '(none)')")
    $lines.Add("Subject: $(Get-Field -Object $commit -Name 'subject' -Default '(none)')")
    $lines.Add("Changed files: $(Format-ListText $changed)")
    $envKeys = New-Object System.Collections.Generic.List[string]
    if ($env -is [System.Collections.IDictionary]) {
        foreach ($key in @($env.Keys)) { $envKeys.Add([string]$key) }
    }
    elseif ($env) {
        foreach ($prop in $env.PSObject.Properties) {
            if ($prop.MemberType -eq 'NoteProperty') { $envKeys.Add($prop.Name) }
        }
    }
    $sortedKeys = @($envKeys)
    [Array]::Sort($sortedKeys, [StringComparer]::Ordinal)
    $lines.Add("Environment keys: $(Format-ListText $sortedKeys)")
    if ($deps.Count -eq 0) {
        $lines.Add('Dependencies: (none listed)')
    }
    else {
        $lines.Add('Dependencies:')
        foreach ($dep in $deps) {
            $depName = Get-Field -Object $dep -Name 'name' -Default 'dependency'
            $depStatus = Get-Field -Object $dep -Name 'status' -Default ''
            $depReason = Get-Field -Object $dep -Name 'reason' -Default ''
            $lines.Add("  - $depName status=$depStatus $depReason")
        }
    }
    return ($lines -join "`n")
}

function Select-BundleSlice {
    param($Bundle, [int]$Index)

    $allFailures = @(Get-FieldList -Object $Bundle -Name 'failures')
    if ($allFailures.Count -eq 0) {
        throw 'Evidence bundle contains no failures.'
    }

    if ($Index -lt 0 -or $allFailures.Count -eq 1) {
        return $Bundle
    }

    if ($Index -ge $allFailures.Count) {
        throw "FailureIndex $Index is out of range. Bundle has $($allFailures.Count) failure(s)."
    }

    $selected = @($allFailures[$Index])
    $correlation = Get-Field -Object $Bundle -Name 'correlation'
    $changed = @(Get-FieldList -Object $correlation -Name 'changedFiles')
    $history = New-Object System.Collections.ArrayList
    foreach ($entry in @(Get-FieldList -Object $Bundle -Name 'history')) {
        if (Test-HistoryRelevant -Entry $entry -Failures $selected -ChangedFiles $changed) {
            [void]$history.Add($entry)
        }
    }
    $consulted = $false
    if ((Get-Field -Object $Bundle -Name 'historyConsulted' -Default $false) -eq $true) { $consulted = $true }
    $trust = Get-TrustAssessment -Failures $selected -Correlation $correlation -History $history -HistoryConsulted $consulted

    return @{
        schemaVersion    = Get-Field -Object $Bundle -Name 'schemaVersion'
        id               = Get-Field -Object $Bundle -Name 'id'
        collectedAt      = Get-Field -Object $Bundle -Name 'collectedAt'
        sources          = Get-Field -Object $Bundle -Name 'sources'
        correlation      = $correlation
        historyConsulted = $consulted
        history          = $history
        run              = Get-Field -Object $Bundle -Name 'run'
        failures         = $selected
        sharedEvidence   = Get-Field -Object $Bundle -Name 'sharedEvidence'
        warnings         = Get-Field -Object $Bundle -Name 'warnings'
        trust            = $trust
    }
}

function Get-PromptTemplate {
    param([string]$StageTitle)
    $templatePath = Join-Path (Join-Path $RepoRoot 'prompts') 'failure-intelligence-prompts.md'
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

function Get-StageText {
    param([string]$Path, [string]$Placeholder)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $Placeholder }
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Stage file not found: $Path"
    }
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8).Trim()
}

function Expand-Prompt {
    param(
        [string]$Template,
        [string]$EvidenceJson,
        [string]$TrustSummary,
        [string]$CorrelationSummary,
        [string]$Stage1,
        [string]$Stage2,
        [string]$Stage3,
        [string]$Stage4
    )

    $result = $Template
    $result = $result.Replace('{{EVIDENCE_JSON}}', $EvidenceJson)
    $result = $result.Replace('{{TRUST_SUMMARY}}', $TrustSummary)
    $result = $result.Replace('{{CORRELATION_SUMMARY}}', $CorrelationSummary)
    $result = $result.Replace('{{STAGE_1_OUTPUT}}', $Stage1)
    $result = $result.Replace('{{STAGE_2_OUTPUT}}', $Stage2)
    $result = $result.Replace('{{STAGE_3_OUTPUT}}', $Stage3)
    $result = $result.Replace('{{STAGE_4_OUTPUT}}', $Stage4)
    return $result
}

# --- Main ---

$resolvedEvidence = Get-EvidencePath
$bundle = Read-JsonFile -Path $resolvedEvidence
$validationErrors = @(Test-FailureEvidenceBundle -Bundle $bundle)
if ($validationErrors.Count -gt 0) {
    throw ("Evidence bundle failed validation:`n" + ($validationErrors -join "`n"))
}

$slice = Select-BundleSlice -Bundle $bundle -Index $FailureIndex
$proceed = Get-Field -Object (Get-Field -Object $slice -Name 'trust') -Name 'proceedToClassification' -Default $false
if ($proceed -ne $true -and -not $Force) {
    $trust = Get-Field -Object $slice -Name 'trust'
    $score = Get-Field -Object $trust -Name 'evidenceScore' -Default 0
    $band = Get-Field -Object $trust -Name 'band' -Default 'low'
    $missing = @(Get-FieldList -Object $trust -Name 'missingEvidence') -join ', '
    throw "Evidence score is $score ($band). Collect missing sources before classification: $missing`nRe-run with -Force to generate prompts anyway."
}

$evidenceJson = ConvertTo-PlainJson -InputObject $slice
$trustSummary = Format-TrustSummary -Bundle $slice
$correlationSummary = Format-CorrelationSummary -Bundle $slice
$stage1 = Get-StageText -Path $Stage1Path -Placeholder '<paste Stage 1 assistant output here>'
$stage2 = Get-StageText -Path $Stage2Path -Placeholder '<paste Stage 2 assistant output here>'
$stage3 = Get-StageText -Path $Stage3Path -Placeholder '<paste Stage 3 assistant output here>'
$stage4 = Get-StageText -Path $Stage4Path -Placeholder '<paste Stage 4 assistant output here>'

$bundleId = [string](Get-Field -Object $slice -Name 'id' -Default 'failure')
$failureCount = @(Get-FieldList -Object $slice -Name 'failures').Count
$collectedAt = [string](Get-Field -Object $slice -Name 'collectedAt' -Default '')
$evidenceDisplay = Get-RepoRelativePath -RepoRoot $RepoRoot -Full $resolvedEvidence

$stages = @(
    @{ Title = 'Stage 1 - Audit evidence'; TemplateKey = 'Stage 1 - Audit evidence' }
    @{ Title = 'Stage 2 - Classify'; TemplateKey = 'Stage 2 - Classify' }
    @{ Title = 'Stage 3 - Reason'; TemplateKey = 'Stage 3 - Reason' }
    @{ Title = 'Stage 4 - Recommend'; TemplateKey = 'Stage 4 - Recommend' }
    @{ Title = 'Stage 5 - Validate'; TemplateKey = 'Stage 5 - Validate' }
)

$sb = New-Object System.Text.StringBuilder
function Add-Line {
    param([string]$Text)
    [void]$sb.Append($Text)
    [void]$sb.Append("`n")
}

Add-Line "# Failure Intelligence Prompt Chain: $bundleId"
Add-Line ''
Add-Line "Generated from bundle collected at: $collectedAt"
Add-Line "Evidence source: $evidenceDisplay"
Add-Line "Failures in this chain: $failureCount"
Add-Line ''
Add-Line 'Send each prompt below to your AI assistant in order, in the same conversation. The evidence bundle is included in Prompt 1.'
Add-Line 'AI suggests. The engineer reviews. The engineer approves. Only then should a system act.'
Add-Line ''
Add-Line '---'
Add-Line ''
Add-Line '# Trust summary (reference)'
Add-Line ''
Add-Line '```'
Add-Line $trustSummary
Add-Line '```'
Add-Line ''
Add-Line '# Correlation (reference)'
Add-Line ''
Add-Line '```'
Add-Line $correlationSummary
Add-Line '```'
Add-Line ''
Add-Line '---'
Add-Line ''

$promptIndex = 1
foreach ($stage in $stages) {
    $template = Get-PromptTemplate -StageTitle $stage.TemplateKey
    $prompt = Expand-Prompt -Template $template -EvidenceJson $evidenceJson -TrustSummary $trustSummary -CorrelationSummary $correlationSummary -Stage1 $stage1 -Stage2 $stage2 -Stage3 $stage3 -Stage4 $stage4

    Add-Line "## PROMPT $promptIndex - $($stage.Title)"
    Add-Line ''
    Add-Line '```'
    Add-Line $prompt
    Add-Line '```'
    Add-Line ''
    $promptIndex++
}

$outputContent = $sb.ToString()
if (-not $outputContent.EndsWith("`n")) { $outputContent += "`n" }

if ($OutputPath) {
    $targetPath = $OutputPath
}
else {
    $outputDir = Join-Path $RepoRoot 'ai-prompts'
    if (-not (Test-Path -LiteralPath $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }
    $fileName = ($bundleId.ToLowerInvariant() -replace '[^a-z0-9\-]', '-') + '-prompts.md'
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
