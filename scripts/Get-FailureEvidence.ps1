<#
.SYNOPSIS
    Collects CI / test failure artifacts and normalizes them into a diagnostic evidence bundle.

.DESCRIPTION
    Implements the deterministic half of the failure-intelligence pipeline:
    collect, normalize, correlate, and score evidence completeness.

    Reads JUnit XML, Playwright JSON reports, log files, environment / build /
    git / dependency sidecars, and optional historical failures. Live git
    metadata is added when -GitPath is supplied and git is available.

    AI classification is intentionally NOT performed here. The bundle is the
    input to Generate-DiagnosticPrompts.ps1.

.PARAMETER ArtifactPath
    File or directory containing failure artifacts (JUnit, Playwright JSON, logs, sidecars).

.PARAMETER GitPath
    Optional path to the source repository used to correlate the failing build with HEAD commit metadata.

.PARAMETER HistoryPath
    Optional JSON file of prior similar failures. Defaults to examples/history/similar-failures.json when present.

.PARAMETER FailureId
    Optional identifier for the output bundle. Defaults to the artifact folder name.

.PARAMETER SaveToFile
    When set, writes the bundle to failure-bundles/{id}.json.

.PARAMETER OutputPath
    Optional explicit output file path. Overrides the default SaveToFile location.

.EXAMPLE
    .\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-timeout -SaveToFile

.EXAMPLE
    .\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\test-stale-locator -HistoryPath .\examples\history\similar-failures.json -SaveToFile
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$ArtifactPath,

    [string]$GitPath,

    [string]$HistoryPath,

    [string]$FailureId,

    [switch]$SaveToFile,

    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot '_Json.ps1')

function ConvertTo-PrettyJson {
    param([object]$InputObject)
    return (ConvertTo-PlainJson -InputObject $InputObject)
}

function Get-RelativePathSafe {
    param([string]$Base, [string]$Full)
    try {
        $basePath = (Resolve-Path -LiteralPath $Base).Path.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
        $fullPath = (Resolve-Path -LiteralPath $Full).Path
        if ($fullPath.StartsWith($basePath, [StringComparison]::OrdinalIgnoreCase)) {
            return $fullPath.Substring($basePath.Length).Replace('\', '/')
        }
        return $fullPath.Replace('\', '/')
    }
    catch {
        return $Full.Replace('\', '/')
    }
}

function ConvertTo-PlainMap {
    param($Object)
    if ($null -eq $Object) { return $null }
    if ($Object -is [string] -or $Object -is [ValueType]) { return $Object }

    if ($Object -is [System.Collections.IDictionary]) {
        $map = @{}
        foreach ($key in @($Object.Keys)) { $map[[string]$key] = ConvertTo-PlainMap $Object[$key] }
        return $map
    }

    if ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string])) {
        $list = New-Object System.Collections.ArrayList
        foreach ($item in $Object) { [void]$list.Add((ConvertTo-PlainMap $item)) }
        return $list
    }

    $map = @{}
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -ne 'NoteProperty') { continue }
        $map[$prop.Name] = ConvertTo-PlainMap $prop.Value
    }
    return $map
}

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

function Get-LogExcerpt {
    param([string]$Path, [int]$MaxChars = 4000)
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) { return '' }
    $raw = $raw.Trim()
    if ($raw.Length -le $MaxChars) { return $raw }
    return $raw.Substring($raw.Length - $MaxChars)
}

function New-Source {
    param([string]$Kind, [string]$Path)
    return @{ kind = $Kind; path = $Path }
}

function Test-JUnitXml {
    param([xml]$Document)
    return $null -ne $Document.SelectSingleNode('//testcase')
}

function ConvertFrom-JUnitFile {
    param([string]$Path, [string]$DisplayPath)

    [xml]$doc = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if (-not (Test-JUnitXml -Document $doc)) { return @() }

    $results = New-Object System.Collections.ArrayList
    foreach ($case in $doc.SelectNodes('//testcase')) {
        $failureNode = $case.SelectSingleNode('failure|error')
        if ($null -eq $failureNode) { continue }

        $durationMs = $null
        if ($case.time) {
            $seconds = 0.0
            if ([double]::TryParse($case.time, [ref]$seconds)) {
                $durationMs = [int][math]::Round($seconds * 1000)
            }
        }

        $stdout = ''
        $stderr = ''
        $outNode = $case.SelectSingleNode('system-out')
        $errNode = $case.SelectSingleNode('system-err')
        if ($outNode) { $stdout = [string]$outNode.InnerText }
        if ($errNode) { $stderr = [string]$errNode.InnerText }

        $stack = [string]$failureNode.InnerText
        $message = [string]$failureNode.GetAttribute('message')
        if ([string]::IsNullOrWhiteSpace($message)) { $message = $stack.Split("`n")[0] }

        [void]$results.Add(@{
            id         = ''
            test       = @{
                name       = [string]$case.GetAttribute('name')
                suite      = [string]$case.GetAttribute('classname')
                file       = $DisplayPath
                classname  = [string]$case.GetAttribute('classname')
                framework  = 'junit'
                durationMs = $durationMs
                status     = 'failed'
            }
            failure    = @{
                message    = $message.Trim()
                type       = [string]$failureNode.GetAttribute('type')
                stackTrace = $stack.Trim()
                stdout     = $stdout.Trim()
                stderr     = $stderr.Trim()
            }
            evidence   = @{
                logs         = New-Object System.Collections.ArrayList
                screenshots  = New-Object System.Collections.ArrayList
                apiResponses = New-Object System.Collections.ArrayList
            }
        })
    }
    return $results
}

function Get-PlaywrightFailedTests {
    param($Node, [string]$FileHint)

    $results = New-Object System.Collections.ArrayList
    if ($null -eq $Node) { return $results }

    $fileHint = $FileHint
    $nodeFile = Get-NoteProperty -Object $Node -Name 'file'
    if ($nodeFile) { $fileHint = [string]$nodeFile }

    $specs = Get-NoteProperty -Object $Node -Name 'specs'
    if ($specs) {
        foreach ($spec in @($specs)) {
            $specFile = $fileHint
            $specFileValue = Get-NoteProperty -Object $spec -Name 'file'
            if ($specFileValue) { $specFile = [string]$specFileValue }
            foreach ($test in @((Get-NoteProperty -Object $spec -Name 'tests' -Default @()))) {
                foreach ($result in @((Get-NoteProperty -Object $test -Name 'results' -Default @()))) {
                    $status = [string](Get-NoteProperty -Object $result -Name 'status')
                    if ($status -notin @('failed', 'timedOut', 'interrupted', 'unexpected')) { continue }

                    $message = ''
                    $stack = ''
                    $error = Get-NoteProperty -Object $result -Name 'error'
                    if ($error) {
                        $message = [string](Get-NoteProperty -Object $error -Name 'message' -Default '')
                        $stack = [string](Get-NoteProperty -Object $error -Name 'stack' -Default '')
                    }

                    $screenshots = New-Object System.Collections.ArrayList
                    $logs = New-Object System.Collections.ArrayList
                    foreach ($att in @((Get-NoteProperty -Object $result -Name 'attachments' -Default @()))) {
                        $name = [string](Get-NoteProperty -Object $att -Name 'name' -Default '')
                        $path = [string](Get-NoteProperty -Object $att -Name 'path' -Default '')
                        $body = Get-NoteProperty -Object $att -Name 'body'
                        $contentType = [string](Get-NoteProperty -Object $att -Name 'contentType' -Default '')
                        if ($name -match 'screenshot' -or $contentType -match 'image/') {
                            [void]$screenshots.Add(@{ name = $name; path = $path })
                        }
                        elseif ($body) {
                            [void]$logs.Add(@{ name = $name; excerpt = [string]$body })
                        }
                    }

                    $durationMs = $null
                    $duration = Get-NoteProperty -Object $result -Name 'duration'
                    if ($null -ne $duration) { $durationMs = [int]$duration }

                    $projectName = Get-NoteProperty -Object $test -Name 'projectName' -Default ''
                    [void]$results.Add(@{
                        id       = ''
                        test     = @{
                            name       = [string](Get-NoteProperty -Object $spec -Name 'title' -Default '')
                            suite      = [string](Get-NoteProperty -Object $Node -Name 'title' -Default '')
                            file       = $specFile
                            classname  = [string]$projectName
                            framework  = 'playwright'
                            durationMs = $durationMs
                            status     = $status
                        }
                        failure  = @{
                            message    = $message.Trim()
                            type       = 'PlaywrightError'
                            stackTrace = $stack.Trim()
                            stdout     = ''
                            stderr     = ''
                        }
                        evidence = @{
                            logs         = $logs
                            screenshots  = $screenshots
                            apiResponses = New-Object System.Collections.ArrayList
                        }
                    })
                }
            }
        }
    }

    foreach ($suite in @((Get-NoteProperty -Object $Node -Name 'suites' -Default @()))) {
        foreach ($child in (Get-PlaywrightFailedTests -Node $suite -FileHint $fileHint)) {
            [void]$results.Add($child)
        }
    }

    return $results
}

function ConvertFrom-PlaywrightFile {
    param([string]$Path)
    $report = Read-JsonFile -Path $Path
    return @(Get-PlaywrightFailedTests -Node $report -FileHint $Path)
}

function Test-PlaywrightReport {
    param($Object)
    if ($null -eq $Object) { return $false }
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.Name -eq 'suites') { return $true }
    }
    return $false
}

function Get-GitExecutable {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = 'C:\Program Files\Git\cmd\git.exe'
    if (Test-Path -LiteralPath $fallback) { return $fallback }
    return $null
}

function Invoke-GitQuiet {
    param([string]$Git, [string]$RepoPath, [string[]]$GitArgs)

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $Git -C $RepoPath @GitArgs 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        return $output
    }
    catch {
        return $null
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

function Get-LiveGitContext {
    param([string]$Path)

    $git = Get-GitExecutable
    if (-not $git) { return $null }
    if (-not (Test-Path -LiteralPath $Path)) { return $null }

    $sha = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('rev-parse', 'HEAD')
    if (-not $sha) { return $null }
    $branch = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('rev-parse', '--abbrev-ref', 'HEAD')
    $subject = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%s')
    $author = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%an')
    $authoredAt = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%cI')
    $files = @(Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD'))

    return @{
        branch       = [string]$branch
        sha          = [string]$sha
        author       = [string]$author
        authoredAt   = [string]$authoredAt
        subject      = [string]$subject
        changedFiles = @($files)
    }
}

function New-Slug {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return 'failure' }
    $slug = $Text.ToLower() -replace '[^a-z0-9]+', '-'
    $slug = $slug.Trim('-')
    if ($slug.Length -gt 60) { $slug = $slug.Substring(0, 60).Trim('-') }
    return $slug
}

function ConvertTo-HistoryEntry {
    param($Entry)
    $mapped = ConvertTo-PlainMap $Entry
    if ($mapped -is [hashtable]) {
        $list = New-Object System.Collections.ArrayList
        if ($mapped.ContainsKey('changedFiles') -and $null -ne $mapped['changedFiles']) {
            foreach ($item in @($mapped['changedFiles'])) {
                if ($null -ne $item -and [string]$item -ne '') {
                    [void]$list.Add([string]$item)
                }
            }
        }
        $mapped['changedFiles'] = $list
    }
    return $mapped
}

function Get-TrustAssessment {
    param(
        $Failures,
        $Correlation,
        $History
    )

    $present = New-Object System.Collections.ArrayList
    $missing = New-Object System.Collections.ArrayList
    $score = 0

    $hasTest = $Failures.Count -gt 0
    $hasStack = $false
    $hasLogs = $false
    $hasShot = $false
    $hasApi = $false

    foreach ($failure in $Failures) {
        if ($failure.failure.stackTrace) { $hasStack = $true }
        if ($failure.failure.stdout -or $failure.failure.stderr) { $hasLogs = $true }
        if ($failure.evidence.logs.Count -gt 0) { $hasLogs = $true }
        if ($failure.evidence.screenshots.Count -gt 0) { $hasShot = $true }
        if ($failure.evidence.apiResponses.Count -gt 0) { $hasApi = $true }
    }

    $checks = @(
        @{ name = 'testResult'; present = $hasTest; points = 15 }
        @{ name = 'stackTrace'; present = $hasStack; points = 20 }
        @{ name = 'logs'; present = $hasLogs; points = 15 }
        @{ name = 'screenshot'; present = $hasShot; points = 5 }
        @{ name = 'apiResponse'; present = $hasApi; points = 10 }
        @{ name = 'environment'; present = ($null -ne $Correlation.environment -and $Correlation.environment.Count -gt 0); points = 10 }
        @{ name = 'configuration'; present = ($null -ne $Correlation.configuration -and $Correlation.configuration.Count -gt 0); points = 5 }
        @{ name = 'build'; present = ($null -ne $Correlation.build -and $Correlation.build.Count -gt 0); points = 5 }
        @{ name = 'commit'; present = ($null -ne $Correlation.commit -and $Correlation.commit.Count -gt 0); points = 15 }
        @{ name = 'dependencies'; present = ($Correlation.dependencies.Count -gt 0); points = 5 }
        @{ name = 'history'; present = ($History.Count -gt 0); points = 10 }
    )

    $earned = 0
    $max = 0
    foreach ($check in $checks) {
        $max += $check.points
        if ($check.present) {
            $earned += $check.points
            [void]$present.Add($check.name)
        }
        else {
            [void]$missing.Add($check.name)
        }
    }

    $score = 0
    if ($max -gt 0) {
        $score = [int][math]::Round((100.0 * $earned) / $max)
    }

    $band = 'low'
    if ($score -ge 80) { $band = 'high' }
    elseif ($score -ge 50) { $band = 'medium' }

    return @{
        evidenceScore            = $score
        band                     = $band
        presentEvidence          = $present
        missingEvidence          = $missing
        humanApprovalRequired    = $true
        proceedToClassification  = ($score -ge 50)
    }
}

# --- Main ---

if (-not (Test-Path -LiteralPath $ArtifactPath)) {
    throw "Artifact path not found: $ArtifactPath"
}

$resolvedArtifacts = (Resolve-Path -LiteralPath $ArtifactPath).Path
$artifactRoot = $resolvedArtifacts
if (-not (Test-Path -LiteralPath $resolvedArtifacts -PathType Container)) {
    $artifactRoot = Split-Path $resolvedArtifacts -Parent
}

$files = @()
if (Test-Path -LiteralPath $resolvedArtifacts -PathType Container) {
    $files = @(Get-ChildItem -LiteralPath $resolvedArtifacts -Recurse -File)
}
else {
    $files = @(Get-Item -LiteralPath $resolvedArtifacts)
}

$sources = New-Object System.Collections.ArrayList
$failures = New-Object System.Collections.ArrayList
$sharedLogs = New-Object System.Collections.ArrayList
$correlation = @{
    build          = @{}
    commit         = @{}
    environment    = @{}
    configuration  = @{}
    dependencies   = New-Object System.Collections.ArrayList
    changedFiles   = New-Object System.Collections.ArrayList
}
$history = New-Object System.Collections.ArrayList

foreach ($file in $files) {
    $rel = Get-RelativePathSafe -Base $artifactRoot -Full $file.FullName
    $name = $file.Name.ToLower()
    $ext = $file.Extension.ToLower()

    if ($ext -eq '.xml') {
        try {
            $parsed = @(ConvertFrom-JUnitFile -Path $file.FullName -DisplayPath $rel)
            if ($parsed.Count -gt 0) {
                [void]$sources.Add((New-Source -Kind 'junit' -Path $rel))
                foreach ($item in $parsed) { [void]$failures.Add($item) }
                continue
            }
        }
        catch { }
    }

    if ($ext -eq '.json') {
        $json = $null
        try { $json = Read-JsonFile -Path $file.FullName } catch { }

        if ($name -eq 'git-context.json' -and $json) {
            $correlation.commit = ConvertTo-PlainMap $json
            $changedFiles = Get-NoteProperty -Object $json -Name 'changedFiles'
            if ($changedFiles) {
                foreach ($changed in @($changedFiles)) { [void]$correlation.changedFiles.Add([string]$changed) }
            }
            [void]$sources.Add((New-Source -Kind 'git' -Path $rel))
            continue
        }
        if ($name -eq 'environment.json' -and $json) {
            $correlation.environment = ConvertTo-PlainMap $json
            [void]$sources.Add((New-Source -Kind 'environment' -Path $rel))
            continue
        }
        if ($name -in @('configuration.json', 'config.json') -and $json) {
            $correlation.configuration = ConvertTo-PlainMap $json
            [void]$sources.Add((New-Source -Kind 'configuration' -Path $rel))
            continue
        }
        if ($name -eq 'build.json' -and $json) {
            $correlation.build = ConvertTo-PlainMap $json
            [void]$sources.Add((New-Source -Kind 'build' -Path $rel))
            continue
        }
        if ($name -eq 'dependencies.json' -and $json) {
            $deps = ConvertTo-PlainMap $json
            $services = $null
            if ($deps -is [hashtable] -and $deps.ContainsKey('services')) { $services = $deps['services'] }
            if ($services) {
                foreach ($svc in $services) { [void]$correlation.dependencies.Add($svc) }
            }
            elseif ($deps -is [System.Collections.IEnumerable] -and -not ($deps -is [hashtable])) {
                foreach ($svc in $deps) { [void]$correlation.dependencies.Add($svc) }
            }
            [void]$sources.Add((New-Source -Kind 'dependency' -Path $rel))
            continue
        }
        if ($name -eq 'api-response.json' -and $json) {
            [void]$sharedLogs.Add(@{ kind = 'api'; map = (ConvertTo-PlainMap $json) })
            [void]$sources.Add((New-Source -Kind 'generic-json' -Path $rel))
            continue
        }
        if ($name -in @('similar-failures.json', 'history.json') -and $json) {
            foreach ($entry in @($json)) { [void]$history.Add((ConvertTo-HistoryEntry $entry)) }
            [void]$sources.Add((New-Source -Kind 'history' -Path $rel))
            continue
        }
        if ($json -and (Test-PlaywrightReport -Object $json)) {
            $parsed = @(ConvertFrom-PlaywrightFile -Path $file.FullName)
            if ($parsed.Count -gt 0) {
                [void]$sources.Add((New-Source -Kind 'playwright' -Path $rel))
                foreach ($item in $parsed) { [void]$failures.Add($item) }
                continue
            }
        }
    }

    if ($ext -in @('.log', '.txt')) {
        [void]$sharedLogs.Add(@{
            kind    = 'log'
            name    = $file.Name
            path    = $rel
            excerpt = Get-LogExcerpt -Path $file.FullName
        })
        [void]$sources.Add((New-Source -Kind 'log' -Path $rel))
    }
}

if ($GitPath) {
    $live = $null
    try { $live = Get-LiveGitContext -Path $GitPath } catch { $live = $null }
    if ($live) {
        if ($correlation.commit.Count -eq 0) { $correlation.commit = $live }
        foreach ($changed in @($live.changedFiles)) {
            if ($correlation.changedFiles -notcontains $changed) {
                [void]$correlation.changedFiles.Add([string]$changed)
            }
        }
        [void]$sources.Add((New-Source -Kind 'git' -Path $GitPath))
    }
}

if ($HistoryPath) {
    if (-not (Test-Path -LiteralPath $HistoryPath)) {
        throw "History path not found: $HistoryPath"
    }
    $histJson = Read-JsonFile -Path $HistoryPath
    foreach ($entry in @($histJson)) { [void]$history.Add((ConvertTo-HistoryEntry $entry)) }
    [void]$sources.Add((New-Source -Kind 'history' -Path $HistoryPath))
}
elseif ($history.Count -eq 0) {
    $defaultHistory = Join-Path $RepoRoot 'examples'
    $defaultHistory = Join-Path $defaultHistory 'history'
    $defaultHistory = Join-Path $defaultHistory 'similar-failures.json'
    if (Test-Path -LiteralPath $defaultHistory) {
        $histJson = Read-JsonFile -Path $defaultHistory
        foreach ($entry in @($histJson)) { [void]$history.Add((ConvertTo-HistoryEntry $entry)) }
        [void]$sources.Add((New-Source -Kind 'history' -Path (Get-RelativePathSafe -Base $RepoRoot -Full $defaultHistory)))
    }
}

if ($failures.Count -eq 0) {
    throw "No failed tests found under $resolvedArtifacts. Provide JUnit XML or a Playwright JSON report."
}

foreach ($failure in $failures) {
    $failure.id = New-Slug -Text $failure.test.name
    foreach ($log in $sharedLogs) {
        if ($log.kind -eq 'api') {
            [void]$failure.evidence.apiResponses.Add($log.map)
        }
        else {
            [void]$failure.evidence.logs.Add(@{
                name    = $log.name
                path    = $log.path
                excerpt = $log.excerpt
            })
        }
    }
}

$bundleId = $FailureId
if ([string]::IsNullOrWhiteSpace($bundleId)) {
    $bundleId = New-Slug -Text (Split-Path $artifactRoot -Leaf)
}

$trust = Get-TrustAssessment -Failures $failures -Correlation $correlation -History $history

$bundle = @{
    schemaVersion = '1.0'
    id            = $bundleId
    collectedAt   = [DateTime]::UtcNow.ToString('o')
    sources       = $sources
    correlation   = $correlation
    history       = $history
    failures      = $failures
    trust         = $trust
}

$json = ConvertTo-PrettyJson -InputObject $bundle

if ($OutputPath) {
    $targetPath = $OutputPath
}
elseif ($SaveToFile) {
    $outputDir = Join-Path $RepoRoot 'failure-bundles'
    if (-not (Test-Path -LiteralPath $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }
    $targetPath = Join-Path $outputDir ($bundleId + '.json')
}
else {
    Write-Output $json
    Write-Host "Failures: $($failures.Count)  Evidence score: $($trust.evidenceScore) ($($trust.band))"
    return
}

$parent = Split-Path $targetPath -Parent
if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
}

$utf8 = New-Object System.Text.UTF8Encoding $false
$fullTarget = $targetPath
if (-not [IO.Path]::IsPathRooted($fullTarget)) {
    $fullTarget = Join-Path (Get-Location).Path $fullTarget
}
[IO.File]::WriteAllText($fullTarget, $json, $utf8)

Write-Host "Saved evidence bundle to $fullTarget"
Write-Host "Failures: $($failures.Count)  Evidence score: $($trust.evidenceScore) ($($trust.band))"
if (-not $trust.proceedToClassification) {
    Write-Host "Evidence is incomplete. Collect missing sources before classification: $($trust.missingEvidence -join ', ')"
}
