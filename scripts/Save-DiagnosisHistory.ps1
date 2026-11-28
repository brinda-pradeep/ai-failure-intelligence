<#
.SYNOPSIS
    Appends an engineer-approved diagnosis to a failure history file.

.DESCRIPTION
    Reads the Stage 5 JSON document described by schema/diagnosis.schema.json.
    The file is written only when the verdict is approve-for-engineer-review
    and the caller passes -Approve. Anything else throws and leaves the history
    file untouched.

.PARAMETER DiagnosisPath
    Path to the Stage 5 JSON document.

.PARAMETER HistoryPath
    History JSON array to create or update.

.PARAMETER BundlePath
    Optional evidence bundle. When supplied, testName must match a failure in the bundle.

.PARAMETER Approve
    Required. Confirms that an engineer accepted the diagnosis.

.EXAMPLE
    .\scripts\Save-DiagnosisHistory.ps1 -DiagnosisPath .\out\diagnosis.json -HistoryPath .\out\history.json -Approve
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$DiagnosisPath,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$HistoryPath,

    [string]$BundlePath,

    [switch]$Approve
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot '_Json.ps1')
. (Join-Path $PSScriptRoot '_Common.ps1')

$Categories = @('test', 'product', 'configuration', 'environment', 'infrastructure', 'dependency')
$Actions = @('fix-test', 'fix-product', 'fix-config', 'retry-environment', 'page-platform', 'collect-more-evidence')

if (-not $Approve) {
    throw 'Human approval is required. Re-run with -Approve after you accept the diagnosis. Nothing was written.'
}

if (-not (Test-Path -LiteralPath $DiagnosisPath)) {
    throw "Diagnosis file not found: $DiagnosisPath"
}

$diagnosis = Read-JsonFile -Path $DiagnosisPath
$verdict = [string](Get-Field -Object $diagnosis -Name 'verdict' -Default '')
if ($verdict -ne 'approve-for-engineer-review') {
    throw "Refusing to record history for verdict '$verdict'. Only approve-for-engineer-review can be saved."
}

$category = [string](Get-Field -Object $diagnosis -Name 'primaryCategory' -Default '')
if ($category -notin $Categories) {
    throw "primaryCategory must be one of: $($Categories -join ', ')"
}

$action = [string](Get-Field -Object $diagnosis -Name 'nextAction' -Default '')
if ($action -notin $Actions) {
    throw "nextAction must be one of: $($Actions -join ', ')"
}

$testName = [string](Get-Field -Object $diagnosis -Name 'testName' -Default '')
if ([string]::IsNullOrWhiteSpace($testName)) {
    throw 'testName is required.'
}

$summary = [string](Get-Field -Object $diagnosis -Name 'summary' -Default '')
if ([string]::IsNullOrWhiteSpace($summary)) {
    throw 'summary is required.'
}

$bundleId = [string](Get-Field -Object $diagnosis -Name 'bundleId' -Default '')
$failureId = [string](Get-Field -Object $diagnosis -Name 'failureId' -Default '')

if ($BundlePath) {
    if (-not (Test-Path -LiteralPath $BundlePath)) {
        throw "Bundle file not found: $BundlePath"
    }
    $bundle = Read-JsonFile -Path $BundlePath
    if ([string]::IsNullOrWhiteSpace($bundleId)) {
        $bundleId = [string](Get-Field -Object $bundle -Name 'id' -Default '')
    }
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($failure in @(Get-FieldList -Object $bundle -Name 'failures')) {
        $name = [string](Get-Field -Object (Get-Field -Object $failure -Name 'test') -Name 'name' -Default '')
        if ($name) { $names.Add($name) }
        if ([string]::IsNullOrWhiteSpace($failureId)) {
            $id = [string](Get-Field -Object $failure -Name 'id' -Default '')
            if ($name -eq $testName) { $failureId = $id }
        }
    }
    $known = $false
    foreach ($name in $names) {
        if ($name.Equals($testName, [StringComparison]::OrdinalIgnoreCase)) { $known = $true }
    }
    if (-not $known) {
        throw "testName '$testName' is not in the evidence bundle."
    }
}

if ([string]::IsNullOrWhiteSpace($failureId)) { $failureId = (New-Slug -Text $testName) }
if ([string]::IsNullOrWhiteSpace($bundleId)) { $bundleId = 'bundle' }

$changed = New-Object System.Collections.ArrayList
foreach ($file in @(Get-FieldList -Object $diagnosis -Name 'changedFiles')) {
    if (-not [string]::IsNullOrWhiteSpace([string]$file)) { [void]$changed.Add([string]$file) }
}

$dateText = [string](Get-Field -Object $diagnosis -Name 'date' -Default '')
if ([string]::IsNullOrWhiteSpace($dateText)) {
    $dateText = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
}
else {
    $dateText = ConvertTo-UtcTimestamp -Value $dateText
}

$entryId = 'diag-' + (New-Slug -Text "$bundleId-$failureId" -MaxLength 100)
$entry = @{
    id           = $entryId
    date         = $dateText
    testName     = $testName
    category     = $category
    summary      = $summary
    resolution   = "Approved for engineer review. Next action: $action."
    changedFiles = $changed
}

$existing = New-Object System.Collections.ArrayList
if (Test-Path -LiteralPath $HistoryPath) {
    $current = Read-JsonFile -Path $HistoryPath
    foreach ($item in @($current)) {
        if ($null -eq $item) { continue }
        $map = ConvertTo-PlainMap $item
        $itemId = [string](Get-Field -Object $map -Name 'id' -Default '')
        if ($itemId -eq $entryId) { continue }
        [void]$existing.Add($map)
    }
}
[void]$existing.Add($entry)

$json = ConvertTo-PlainJson -InputObject $existing
if (-not $json.EndsWith("`n")) { $json += "`n" }

$parent = Split-Path $HistoryPath -Parent
if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
}

$fullTarget = $HistoryPath
if (-not [IO.Path]::IsPathRooted($fullTarget)) {
    $fullTarget = Join-Path (Get-Location).Path $fullTarget
}

$utf8 = New-Object System.Text.UTF8Encoding $false
[IO.File]::WriteAllText($fullTarget, $json, $utf8)
Write-Host "Recorded approved diagnosis $entryId in $fullTarget"
