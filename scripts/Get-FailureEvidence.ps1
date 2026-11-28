<#
.SYNOPSIS
    Collects CI / test failure artifacts and normalizes them into a diagnostic evidence bundle.

.DESCRIPTION
    Implements the deterministic half of the failure-intelligence pipeline:
    collect, normalize, correlate, and score evidence completeness.

    Reads JUnit XML, Playwright JSON reports, log files, screenshot images,
    API captures, environment / configuration / build / git / dependency
    sidecars, and optional historical failures from the same drop. Live git
    metadata is taken from the build sourceVersion when that file is present,
    otherwise from HEAD.

    History is opt-in. Pass -HistoryPath, or drop similar-failures.json /
    history.json in the artifact folder. Only entries that match a failing
    test name or a changed file are attached.

    AI classification is intentionally NOT performed here. The bundle is the
    input to Generate-DiagnosticPrompts.ps1.

.PARAMETER ArtifactPath
    File or directory containing failure artifacts (JUnit, Playwright JSON, logs, sidecars).

.PARAMETER GitPath
    Optional path to the source repository used to correlate the failing build.

.PARAMETER HistoryPath
    Optional JSON file of prior failures. Rows that do not match this run are omitted.
    There is no default. The sample file is examples/history/similar-failures.json.

.PARAMETER FailureId
    Optional identifier for the output bundle. Defaults to the artifact folder name.

.PARAMETER CollectedAt
    Optional UTC timestamp for reproducible bundles. Defaults to the current time.

.PARAMETER SaveToFile
    When set, writes the bundle to failure-bundles/{id}.json.

.PARAMETER OutputPath
    Optional explicit output file path. Overrides the default SaveToFile location.

.EXAMPLE
    .\scripts\Get-FailureEvidence.ps1 -ArtifactPath .\examples\product-api-500 -HistoryPath .\examples\history\similar-failures.json -SaveToFile
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$ArtifactPath,

    [string]$GitPath,

    [string]$HistoryPath,

    [string]$FailureId,

    [string]$CollectedAt,

    [switch]$SaveToFile,

    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot '_Json.ps1')
. (Join-Path $PSScriptRoot '_Common.ps1')

function Get-RelativeArtifactPath {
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

function Read-XmlDocument {
    param([string]$Path)
    $settings = New-Object System.Xml.XmlReaderSettings
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = $null
    try {
        $reader = [System.Xml.XmlReader]::Create($Path, $settings)
        $doc = New-Object System.Xml.XmlDocument
        $doc.XmlResolver = $null
        $doc.Load($reader)
        return $doc
    }
    finally {
        if ($null -ne $reader) { $reader.Dispose() }
    }
}

function New-Source {
    param([string]$Kind, [string]$Path)
    return @{ kind = $Kind; path = $Path }
}

function New-EmptyEvidence {
    return @{
        logs         = New-Object System.Collections.ArrayList
        screenshots  = New-Object System.Collections.ArrayList
        apiResponses = New-Object System.Collections.ArrayList
    }
}

function ConvertTo-InvariantMilliseconds {
    param([string]$SecondsText)
    if ([string]::IsNullOrWhiteSpace($SecondsText)) { return $null }
    $seconds = 0.0
    $ok = [double]::TryParse(
        $SecondsText,
        [System.Globalization.NumberStyles]::Float,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [ref]$seconds
    )
    if (-not $ok) { return $null }
    return [int][math]::Round($seconds * 1000)
}

function ConvertTo-UnixNewlines {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    return (($Text -replace "`r`n", "`n") -replace "`r", "`n")
}

function Get-LogExcerpt {
    param([string]$Path, [int]$MaxChars = 4000)
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) { return '' }
    # Checkout uses LF. A Windows working tree may still hold CRLF. Store one form.
    $raw = (ConvertTo-UnixNewlines -Text $raw).Trim()
    if ($raw.Length -le $MaxChars) { return (Protect-SensitiveText -Text $raw) }

    $lines = @($raw -split "`r?`n")
    $index = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '(?i)exception|error|fail|timed out|timeout|ImagePull') {
            $index = $i
            break
        }
    }
    if ($index -lt 0) { $index = $lines.Count - 1 }
    $start = $index - 15
    if ($start -lt 0) { $start = 0 }
    $end = $index + 25
    if ($end -ge $lines.Count) { $end = $lines.Count - 1 }
    $slice = ($lines[$start..$end] -join "`n").Trim()
    if ($slice.Length -gt $MaxChars) { $slice = $slice.Substring(0, $MaxChars) }
    return (Protect-SensitiveText -Text $slice)
}

function ConvertTo-StreamText {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return (Protect-SensitiveText -Text $Value.Trim()) }
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($item in @($Value)) {
        if ($null -eq $item) { continue }
        if ($item -is [string]) {
            $parts.Add($item)
            continue
        }
        $text = Get-Field -Object $item -Name 'text' -Default ''
        if (-not [string]::IsNullOrWhiteSpace([string]$text)) { $parts.Add([string]$text) }
    }
    return (Protect-SensitiveText -Text (($parts -join "`n").Trim()))
}

function Get-JUnitRunSlice {
    param([xml]$Document)
    $cases = @($Document.SelectNodes('//testcase'))
    $tests = $cases.Count
    $failures = 0
    $errors = 0
    $skipped = 0
    foreach ($case in $cases) {
        if ($case.SelectSingleNode('failure')) { $failures++ }
        elseif ($case.SelectSingleNode('error')) { $errors++ }
        elseif ($case.SelectSingleNode('skipped')) { $skipped++ }
    }
    return @{ tests = $tests; failures = $failures; errors = $errors; skipped = $skipped }
}

function ConvertFrom-JUnitFile {
    param([string]$Path, [string]$DisplayPath)

    $doc = Read-XmlDocument -Path $Path
    $cases = @($doc.SelectNodes('//testcase'))
    if ($cases.Count -eq 0) { return ,@() }

    $results = New-Object System.Collections.ArrayList
    foreach ($case in $cases) {
        $failureNode = $case.SelectSingleNode('failure|error')
        if ($null -eq $failureNode) { continue }

        $status = 'failed'
        if ($case.SelectSingleNode('error') -and -not $case.SelectSingleNode('failure')) { $status = 'error' }

        $stdout = ''
        $stderr = ''
        $outNode = $case.SelectSingleNode('system-out')
        $errNode = $case.SelectSingleNode('system-err')
        if ($outNode) { $stdout = Protect-SensitiveText -Text ([string]$outNode.InnerText).Trim() }
        if ($errNode) { $stderr = Protect-SensitiveText -Text ([string]$errNode.InnerText).Trim() }

        $stack = Protect-SensitiveText -Text ([string]$failureNode.InnerText).Trim()
        $message = Protect-SensitiveText -Text ([string]$failureNode.GetAttribute('message')).Trim()
        if ([string]::IsNullOrWhiteSpace($message)) {
            $message = $stack.Split("`n")[0].Trim()
        }

        [void]$results.Add(@{
            id       = ''
            test     = @{
                name       = [string]$case.GetAttribute('name')
                suite      = [string]$case.GetAttribute('classname')
                file       = $DisplayPath
                classname  = [string]$case.GetAttribute('classname')
                framework  = 'junit'
                durationMs = (ConvertTo-InvariantMilliseconds -SecondsText ([string]$case.GetAttribute('time')))
                status     = $status
            }
            failure  = @{
                message    = $message
                type       = [string]$failureNode.GetAttribute('type')
                stackTrace = $stack
                stdout     = $stdout
                stderr     = $stderr
            }
            evidence = (New-EmptyEvidence)
        })
    }
    return ,@($results.ToArray())
}

function Get-PlaywrightStats {
    param($Node, $Stats)
    if ($null -eq $Node) { return }
    $specs = @(Get-FieldList -Object $Node -Name 'specs')
    foreach ($spec in $specs) {
        if ($null -eq $spec) { continue }
        foreach ($test in @(Get-FieldList -Object $spec -Name 'tests')) {
            if ($null -eq $test) { continue }
            $Stats.tests++
            $status = [string](Get-Field -Object $test -Name 'status' -Default '')
            if ($status -eq 'skipped') { $Stats.skipped++ }
            elseif ($status -in @('unexpected', 'failed', 'timedOut', 'interrupted')) { $Stats.failures++ }
        }
    }
    foreach ($suite in @(Get-FieldList -Object $Node -Name 'suites')) {
        Get-PlaywrightStats -Node $suite -Stats $Stats
    }
}

function Get-PlaywrightFailedTests {
    param($Node, [string]$FileHint, $Results)
    if ($null -eq $Node) { return }

    $nodeFile = Get-Field -Object $Node -Name 'file'
    if ($nodeFile) { $FileHint = [string]$nodeFile }

    $specs = @(Get-FieldList -Object $Node -Name 'specs')
    foreach ($spec in $specs) {
        if ($null -eq $spec) { continue }
        $specFile = $FileHint
        $specFileValue = Get-Field -Object $spec -Name 'file'
        if ($specFileValue) { $specFile = [string]$specFileValue }
        foreach ($test in @(Get-FieldList -Object $spec -Name 'tests')) {
            $attempt = 0
            foreach ($result in @(Get-FieldList -Object $test -Name 'results')) {
                $attempt++
                $status = [string](Get-Field -Object $result -Name 'status' -Default '')
                if ($status -notin @('failed', 'timedOut', 'interrupted', 'unexpected')) { continue }

                $message = ''
                $stack = ''
                $error = Get-Field -Object $result -Name 'error'
                if ($error) {
                    $message = Protect-SensitiveText -Text ([string](Get-Field -Object $error -Name 'message' -Default '')).Trim()
                    $stack = Protect-SensitiveText -Text ([string](Get-Field -Object $error -Name 'stack' -Default '')).Trim()
                }

                $retry = Get-Field -Object $result -Name 'retry'
                $attemptNumber = $attempt
                if ($null -ne $retry -and (Test-WholeNumber $retry)) { $attemptNumber = [int]$retry + 1 }

                $screenshots = New-Object System.Collections.ArrayList
                $logs = New-Object System.Collections.ArrayList
                foreach ($att in @(Get-FieldList -Object $result -Name 'attachments')) {
                    $name = [string](Get-Field -Object $att -Name 'name' -Default '')
                    $path = [string](Get-Field -Object $att -Name 'path' -Default '')
                    $body = Get-Field -Object $att -Name 'body'
                    $contentType = [string](Get-Field -Object $att -Name 'contentType' -Default '')
                    if ($name -match '(?i)screenshot' -or $contentType -match '(?i)image/') {
                        [void]$screenshots.Add(@{ name = $name; path = $path })
                    }
                    elseif ($null -ne $body -and -not [string]::IsNullOrWhiteSpace([string]$body)) {
                        [void]$logs.Add(@{ name = $name; excerpt = (Protect-SensitiveText -Text ([string]$body)) })
                    }
                }

                $durationMs = $null
                $duration = Get-Field -Object $result -Name 'duration'
                if ($null -ne $duration -and (Test-WholeNumber $duration)) { $durationMs = [int]$duration }

                $projectName = [string](Get-Field -Object $test -Name 'projectName' -Default '')
                [void]$Results.Add(@{
                    id       = ''
                    test     = @{
                        name       = [string](Get-Field -Object $spec -Name 'title' -Default '')
                        suite      = [string](Get-Field -Object $Node -Name 'title' -Default '')
                        file       = $specFile
                        classname  = $projectName
                        framework  = 'playwright'
                        durationMs = $durationMs
                        status     = $status
                        attempt    = $attemptNumber
                    }
                    failure  = @{
                        message    = $message
                        type       = 'PlaywrightError'
                        stackTrace = $stack
                        stdout     = (ConvertTo-StreamText -Value (Get-Field -Object $result -Name 'stdout'))
                        stderr     = (ConvertTo-StreamText -Value (Get-Field -Object $result -Name 'stderr'))
                    }
                    evidence = @{
                        logs         = $logs
                        screenshots  = $screenshots
                        apiResponses = (New-Object System.Collections.ArrayList)
                    }
                })
            }
        }
    }

    foreach ($suite in @(Get-FieldList -Object $Node -Name 'suites')) {
        Get-PlaywrightFailedTests -Node $suite -FileHint $FileHint -Results $Results
    }
}

function ConvertFrom-PlaywrightFile {
    param([string]$Path)
    $report = Read-JsonFile -Path $Path
    $results = New-Object System.Collections.ArrayList
    Get-PlaywrightFailedTests -Node $report -FileHint $Path -Results $results
    $stats = @{ tests = 0; failures = 0; errors = 0; skipped = 0 }
    Get-PlaywrightStats -Node $report -Stats $stats
    return @{ failures = @($results.ToArray()); run = $stats }
}

function Test-PlaywrightReport {
    param($Object)
    return $null -ne (Get-Field -Object $Object -Name 'suites')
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
    param([string]$Path, [string]$Revision)

    $git = Get-GitExecutable
    if (-not $git) { return $null }
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    if ([string]::IsNullOrWhiteSpace($Revision)) { $Revision = 'HEAD' }

    $sha = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('rev-parse', $Revision)
    if (-not $sha) { return $null }
    $branch = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('rev-parse', '--abbrev-ref', 'HEAD')
    $subject = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%s', $Revision)
    $author = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%an', $Revision)
    $authoredAt = Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('log', '-1', '--format=%cI', $Revision)
    $files = @(Invoke-GitQuiet -Git $git -RepoPath $Path -GitArgs @('diff-tree', '--root', '--no-commit-id', '--name-only', '-r', $Revision))

    $changed = New-Object System.Collections.ArrayList
    foreach ($file in $files) {
        $name = [string]$file
        if (-not [string]::IsNullOrWhiteSpace($name)) { [void]$changed.Add($name.Trim()) }
    }

    return @{
        branch       = ([string]$branch).Trim()
        sha          = ([string]$sha).Trim()
        author       = ([string]$author).Trim()
        authoredAt   = ([string]$authoredAt).Trim()
        subject      = ([string]$subject).Trim()
        changedFiles = @($changed.ToArray())
    }
}

function New-UniqueFailureId {
    param([string]$Name, [string]$Suite, $Used)
    $base = New-Slug -Text $(if ([string]::IsNullOrWhiteSpace($Suite)) { $Name } else { "$Suite-$Name" })
    $candidate = $base
    $n = 2
    while ($Used.Contains($candidate)) {
        $suffix = "-$n"
        $trim = $base
        $limit = 80 - $suffix.Length
        if ($trim.Length -gt $limit) { $trim = $trim.Substring(0, $limit).Trim('-') }
        $candidate = "$trim$suffix"
        $n++
    }
    [void]$Used.Add($candidate)
    return $candidate
}

function ConvertTo-HistoryEntry {
    param($Entry)
    $mapped = ConvertTo-PlainMap $Entry
    if ($mapped -is [hashtable]) {
        $list = New-Object System.Collections.ArrayList
        $files = $null
        if ($mapped.ContainsKey('changedFiles')) { $files = $mapped['changedFiles'] }
        if ($null -ne $files) {
            foreach ($item in @($files)) {
                if ($null -ne $item -and -not [string]::IsNullOrWhiteSpace([string]$item)) {
                    [void]$list.Add([string]$item)
                }
            }
        }
        $mapped['changedFiles'] = $list
    }
    return $mapped
}

function Add-HistoryEntries {
    param($Json, $Destination)
    if ($null -eq $Json) { return }

    $items = @()
    $notes = @(Get-JsonNoteNames -Object $Json)
    if ($notes.Count -gt 0 -or $Json -is [System.Collections.IDictionary]) {
        $items = @($Json)
    }
    else {
        foreach ($entry in @($Json)) {
            if ($null -ne $entry) { $items += $entry }
        }
    }

    foreach ($entry in $items) {
        if ($null -eq $entry) { continue }
        [void]$Destination.Add((ConvertTo-HistoryEntry $entry))
    }
}

function Get-ApiMatchText {
    param($Api)
    $parts = New-Object System.Collections.Generic.List[string]
    $request = Get-Field -Object $Api -Name 'request'
    $url = [string](Get-Field -Object $request -Name 'url' -Default '')
    if ($url) {
        $parts.Add($url)
        try {
            $uri = [Uri]$url
            if ($uri.AbsolutePath -and $uri.AbsolutePath -ne '/') { $parts.Add($uri.AbsolutePath) }
        }
        catch { }
    }
    $headers = Get-Field -Object $Api -Name 'headers'
    foreach ($headerName in @('x-request-id', 'x-correlation-id', 'request-id')) {
        $header = [string](Get-Field -Object $headers -Name $headerName -Default '')
        if ($header) { $parts.Add($header) }
    }
    return ($parts -join "`n")
}

function Test-TextContains {
    param([string]$Haystack, [string]$Needle)
    if ([string]::IsNullOrWhiteSpace($Haystack) -or [string]::IsNullOrWhiteSpace($Needle)) { return $false }
    return $Haystack.IndexOf($Needle, [StringComparison]::OrdinalIgnoreCase) -ge 0
}

function Test-ScreenshotBelongsToFailure {
    param($Shot, $Failure)
    $path = ([string]$Shot.path).Replace('\', '/')
    $name = [string]$Failure.test.name
    if ($name.Length -ge 4 -and (Test-TextContains -Haystack $path -Needle $name)) { return $true }
    $slug = New-Slug -Text $name
    if ($slug -and $slug -ne 'failure' -and $slug.Length -ge 6 -and (Test-TextContains -Haystack $path -Needle $slug)) { return $true }
    return $false
}

function Add-ScreenshotOnce {
    param($Failure, $Shot)
    $path = [string]$Shot.path
    foreach ($existing in @($Failure.evidence.screenshots)) {
        $existingPath = [string](Get-Field -Object $existing -Name 'path' -Default '')
        if ($existingPath -and $existingPath.Equals($path, [StringComparison]::OrdinalIgnoreCase)) { return }
    }
    [void]$Failure.evidence.screenshots.Add(@{
        name = [string]$Shot.name
        path = $path
    })
}

function Add-RunCounts {
    param($Total, $Slice)
    $Total.tests += [int]$Slice.tests
    $Total.failures += [int]$Slice.failures
    $Total.errors += [int]$Slice.errors
    $Total.skipped += [int]$Slice.skipped
}

# --- Main ---

if (-not (Test-Path -LiteralPath $ArtifactPath)) {
    throw "Artifact path not found: $ArtifactPath"
}

$timestamp = ConvertTo-UtcTimestamp -Value $CollectedAt
$resolvedArtifacts = (Resolve-Path -LiteralPath $ArtifactPath).Path
$artifactRoot = $resolvedArtifacts
if (-not (Test-Path -LiteralPath $resolvedArtifacts -PathType Container)) {
    $artifactRoot = Split-Path $resolvedArtifacts -Parent
}

$files = @()
if (Test-Path -LiteralPath $resolvedArtifacts -PathType Container) {
    $files = @(Get-ChildItem -LiteralPath $resolvedArtifacts -Recurse -File | Sort-Object { $_.FullName.Replace('\', '/').ToLowerInvariant() })
}
else {
    $files = @(Get-Item -LiteralPath $resolvedArtifacts)
}

$sources = New-Object System.Collections.ArrayList
$failures = New-Object System.Collections.ArrayList
$sharedLogs = New-Object System.Collections.ArrayList
$sharedApis = New-Object System.Collections.ArrayList
$sharedShots = New-Object System.Collections.ArrayList
$warnings = New-Object System.Collections.ArrayList
$correlation = @{
    build         = @{}
    commit        = @{}
    environment   = @{}
    configuration = @{}
    dependencies  = New-Object System.Collections.ArrayList
    changedFiles  = New-Object System.Collections.ArrayList
}
$historyCandidates = New-Object System.Collections.ArrayList
$historyConsulted = $false
$run = @{ tests = 0; failures = 0; errors = 0; skipped = 0 }

foreach ($file in $files) {
    $rel = Get-RelativeArtifactPath -Base $artifactRoot -Full $file.FullName
    $name = $file.Name.ToLowerInvariant()
    $ext = $file.Extension.ToLowerInvariant()

    if ($ext -eq '.xml') {
        try {
            $doc = Read-XmlDocument -Path $file.FullName
            $caseCount = @($doc.SelectNodes('//testcase')).Count
            if ($caseCount -eq 0) { continue }
            Add-RunCounts -Total $run -Slice (Get-JUnitRunSlice -Document $doc)
            $parsed = ConvertFrom-JUnitFile -Path $file.FullName -DisplayPath $rel
            [void]$sources.Add((New-Source -Kind 'junit' -Path $rel))
            foreach ($item in @($parsed)) {
                if ($null -ne $item) { [void]$failures.Add($item) }
            }
        }
        catch {
            [void]$warnings.Add("Failed to parse XML ${rel}: $($_.Exception.Message)")
        }
        continue
    }

    if ($ext -eq '.json') {
        $json = $null
        try { $json = Read-JsonFile -Path $file.FullName }
        catch { [void]$warnings.Add("Failed to parse JSON ${rel}: $($_.Exception.Message)") }

        if ($null -eq $json) { continue }

        if ($name -eq 'git-context.json') {
            $correlation.commit = Protect-SensitiveObject (ConvertTo-PlainMap $json)
            $changedFiles = Get-Field -Object $json -Name 'changedFiles' -Default @()
            foreach ($changed in @($changedFiles)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$changed)) {
                    [void]$correlation.changedFiles.Add([string]$changed)
                }
            }
            [void]$sources.Add((New-Source -Kind 'git' -Path $rel))
            continue
        }
        if ($name -eq 'environment.json') {
            $correlation.environment = Protect-SensitiveObject (ConvertTo-PlainMap $json)
            [void]$sources.Add((New-Source -Kind 'environment' -Path $rel))
            continue
        }
        if ($name -in @('configuration.json', 'config.json')) {
            $correlation.configuration = Protect-SensitiveObject (ConvertTo-PlainMap $json)
            [void]$sources.Add((New-Source -Kind 'configuration' -Path $rel))
            continue
        }
        if ($name -eq 'build.json') {
            $correlation.build = Protect-SensitiveObject (ConvertTo-PlainMap $json)
            [void]$sources.Add((New-Source -Kind 'build' -Path $rel))
            continue
        }
        if ($name -eq 'dependencies.json') {
            $deps = ConvertTo-PlainMap $json
            $services = $null
            if ($deps -is [hashtable] -and $deps.ContainsKey('services')) { $services = $deps['services'] }
            if ($services) {
                foreach ($svc in @($services)) { [void]$correlation.dependencies.Add((Protect-SensitiveObject $svc)) }
            }
            elseif ($deps -is [System.Collections.IEnumerable] -and -not ($deps -is [hashtable])) {
                foreach ($svc in @($deps)) { [void]$correlation.dependencies.Add((Protect-SensitiveObject $svc)) }
            }
            [void]$sources.Add((New-Source -Kind 'dependency' -Path $rel))
            continue
        }
        if ($name -eq 'api-response.json') {
            [void]$sharedApis.Add((Protect-SensitiveObject (ConvertTo-PlainMap $json)))
            [void]$sources.Add((New-Source -Kind 'api-response' -Path $rel))
            continue
        }
        if ($name -in @('similar-failures.json', 'history.json')) {
            Add-HistoryEntries -Json $json -Destination $historyCandidates
            $historyConsulted = $true
            [void]$sources.Add((New-Source -Kind 'history' -Path $rel))
            continue
        }
        if (Test-PlaywrightReport -Object $json) {
            $parsedReport = ConvertFrom-PlaywrightFile -Path $file.FullName
            Add-RunCounts -Total $run -Slice $parsedReport.run
            [void]$sources.Add((New-Source -Kind 'playwright' -Path $rel))
            foreach ($item in @($parsedReport.failures)) {
                if ($null -ne $item) { [void]$failures.Add($item) }
            }
            continue
        }
    }

    if ($ext -in @('.log', '.txt')) {
        [void]$sharedLogs.Add(@{
            kind    = 'log'
            name    = $file.Name
            path    = $rel
            excerpt = (Get-LogExcerpt -Path $file.FullName)
        })
        [void]$sources.Add((New-Source -Kind 'log' -Path $rel))
        continue
    }

    if ($ext -in @('.png', '.jpg', '.jpeg', '.webp', '.gif')) {
        [void]$sharedShots.Add(@{
            name = $file.Name
            path = $rel
        })
        [void]$sources.Add((New-Source -Kind 'screenshot' -Path $rel))
    }
}

if ($GitPath) {
    $buildSha = [string](Get-Field -Object $correlation.build -Name 'sourceVersion' -Default '')
    if ([string]::IsNullOrWhiteSpace($buildSha)) {
        $buildSha = [string](Get-Field -Object $correlation.build -Name 'sha' -Default '')
    }
    $live = $null
    $fallbackToHead = $false
    try {
        if (-not [string]::IsNullOrWhiteSpace($buildSha)) {
            $live = Get-LiveGitContext -Path $GitPath -Revision $buildSha
            if ($null -eq $live) { $fallbackToHead = $true }
        }
        if ($null -eq $live) {
            $live = Get-LiveGitContext -Path $GitPath -Revision 'HEAD'
        }
    }
    catch {
        $live = $null
        [void]$warnings.Add("Git correlation failed for ${GitPath}: $($_.Exception.Message)")
    }

    if ($live) {
        if ((Get-MapCount $correlation.commit) -eq 0) { $correlation.commit = $live }
        if ($correlation.changedFiles.Count -eq 0) {
            foreach ($changed in @($live.changedFiles)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$changed)) {
                    [void]$correlation.changedFiles.Add([string]$changed)
                }
            }
        }
        $git = Get-GitExecutable
        $head = $null
        if ($git) { $head = Invoke-GitQuiet -Git $git -RepoPath $GitPath -GitArgs @('rev-parse', 'HEAD') }
        $headText = ([string]$head).Trim()
        if ($fallbackToHead -and $buildSha) {
            [void]$warnings.Add("Build sourceVersion $buildSha was not found in $GitPath. Correlated HEAD $headText instead.")
        }
        elseif ($buildSha -and $headText -and -not $headText.Equals([string]$live.sha, [StringComparison]::OrdinalIgnoreCase)) {
            [void]$warnings.Add("Working tree HEAD $headText differs from build sourceVersion $($live.sha). Correlated the build revision.")
        }
        [void]$sources.Add((New-Source -Kind 'git' -Path ("git:" + $live.sha)))
    }
    elseif ($GitPath) {
        [void]$warnings.Add("Git correlation produced no commit for $GitPath.")
    }
}

if ($HistoryPath) {
    if (-not (Test-Path -LiteralPath $HistoryPath)) {
        throw "History path not found: $HistoryPath"
    }
    $histJson = Read-JsonFile -Path $HistoryPath
    Add-HistoryEntries -Json $histJson -Destination $historyCandidates
    $historyConsulted = $true
    $historyDisplay = $HistoryPath
    if (Test-Path -LiteralPath $HistoryPath) {
        $historyDisplay = Get-RepoRelativePath -RepoRoot $RepoRoot -Full (Resolve-Path -LiteralPath $HistoryPath).Path
    }
    [void]$sources.Add((New-Source -Kind 'history' -Path $historyDisplay))
}

if ($failures.Count -eq 0) {
    $detail = "No failed tests found under $resolvedArtifacts. Provide JUnit XML or a Playwright JSON report."
    if ($warnings.Count -gt 0) {
        $detail = $detail + "`n" + ($warnings -join "`n")
    }
    throw $detail
}

$usedIds = New-Object System.Collections.Generic.List[string]
foreach ($failure in $failures) {
    $suite = [string]$failure.test.classname
    if ($failure.test.framework -eq 'playwright') {
        $suite = [System.IO.Path]::GetFileNameWithoutExtension([string]$failure.test.file)
    }
    $failure.id = New-UniqueFailureId -Name ([string]$failure.test.name) -Suite $suite -Used $usedIds
}

$unmatchedLogs = New-Object System.Collections.ArrayList
$unmatchedApis = New-Object System.Collections.ArrayList
$unmatchedShots = New-Object System.Collections.ArrayList
$onlyFailure = $failures.Count -eq 1

foreach ($log in $sharedLogs) {
    $attached = $false
    foreach ($failure in $failures) {
        $mentioned = Test-TextContains -Haystack ([string]$log.excerpt) -Needle ([string]$failure.test.name)
        if ($onlyFailure -or $mentioned) {
            [void]$failure.evidence.logs.Add(@{
                name    = $log.name
                path    = $log.path
                excerpt = $log.excerpt
            })
            $attached = $true
        }
    }
    if (-not $attached) { [void]$unmatchedLogs.Add($log) }
}

foreach ($shot in $sharedShots) {
    $attached = $false
    foreach ($failure in $failures) {
        if ($onlyFailure -or (Test-ScreenshotBelongsToFailure -Shot $shot -Failure $failure)) {
            Add-ScreenshotOnce -Failure $failure -Shot $shot
            $attached = $true
        }
    }
    if (-not $attached) { [void]$unmatchedShots.Add($shot) }
}

foreach ($api in $sharedApis) {
    $matchText = Get-ApiMatchText -Api $api
    $attached = $false
    foreach ($failure in $failures) {
        $blob = Get-FailureBlob -Failure $failure
        $matched = $onlyFailure
        if (-not $matched) {
            foreach ($needle in @($matchText -split "`n")) {
                if (Test-TextContains -Haystack $blob -Needle $needle) { $matched = $true }
            }
        }
        if ($matched) {
            [void]$failure.evidence.apiResponses.Add($api)
            $attached = $true
        }
    }
    if (-not $attached) { [void]$unmatchedApis.Add($api) }
}

$history = New-Object System.Collections.ArrayList
$seenHistory = @{}
foreach ($entry in $historyCandidates) {
    if (-not (Test-HistoryRelevant -Entry $entry -Failures $failures -ChangedFiles $correlation.changedFiles)) { continue }
    $entryId = [string](Get-Field -Object $entry -Name 'id' -Default '')
    if ($entryId -and $seenHistory.ContainsKey($entryId)) { continue }
    if ($entryId) { $seenHistory[$entryId] = $true }
    [void]$history.Add($entry)
}

$bundleId = $FailureId
if ([string]::IsNullOrWhiteSpace($bundleId)) {
    $bundleId = New-Slug -Text (Split-Path $artifactRoot -Leaf)
}

$trust = Get-TrustAssessment -Failures $failures -Correlation $correlation -History $history -HistoryConsulted $historyConsulted

$sharedEvidence = @{
    logs         = $unmatchedLogs
    apiResponses = $unmatchedApis
}
if ($unmatchedShots.Count -gt 0) {
    $sharedEvidence.screenshots = $unmatchedShots
}

$bundle = @{
    schemaVersion    = '1.1'
    id               = $bundleId
    collectedAt      = $timestamp
    sources          = $sources
    correlation      = $correlation
    historyConsulted = [bool]$historyConsulted
    history          = $history
    run              = $run
    failures         = $failures
    sharedEvidence   = $sharedEvidence
    warnings         = $warnings
    trust            = $trust
}

$validationErrors = @(Test-FailureEvidenceBundle -Bundle $bundle)
if ($validationErrors.Count -gt 0) {
    throw ("Evidence bundle failed validation:`n" + ($validationErrors -join "`n"))
}

$json = ConvertTo-PlainJson -InputObject $bundle
if (-not $json.EndsWith("`n")) { $json += "`n" }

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
foreach ($warning in $warnings) { Write-Warning $warning }
if (-not $trust.proceedToClassification) {
    Write-Host "Evidence is incomplete. Collect missing sources before classification: $($trust.missingEvidence -join ', ')"
}
