# Helpers shared by the failure-intelligence scripts.
# Dot-source scripts/_Json.ps1 before this file.

function Get-Field {
    param($Object, [string]$Name, $Default = $null)
    # The comma keeps a list as one object. A bare return unrolls it, and an
    # empty list then looks like a missing value.
    $value = $Default
    if ($null -ne $Object) {
        if ($Object -is [System.Collections.IDictionary]) {
            if ($Object.Contains($Name)) { $value = $Object[$Name] }
        }
        else {
            foreach ($prop in $Object.PSObject.Properties) {
                if ($prop.Name -eq $Name) { $value = $prop.Value; break }
            }
        }
    }
    return ,$value
}

function Get-FieldList {
    param($Object, [string]$Name)
    $value = Get-Field -Object $Object -Name $Name -Default @()
    if ($null -eq $value) { return }
    if ($value -is [string]) {
        Write-Output $value
        return
    }
    foreach ($item in @($value)) {
        if ($null -ne $item) { Write-Output $item }
    }
}

function Get-MapCount {
    param($Object)
    if ($null -eq $Object) { return 0 }
    if ($Object -is [System.Collections.IDictionary]) { return @($Object.Keys).Count }
    $count = 0
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -eq 'NoteProperty') { $count++ }
    }
    return $count
}

function Read-JsonFile {
    param([string]$Path)
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($raw)) {
        throw "JSON file is empty: $Path"
    }
    # PowerShell 7 sends a JSON array down the pipeline one element at a time.
    # -NoEnumerate keeps the array, including a one-element history file.
    $params = @{ InputObject = $raw }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('NoEnumerate')) {
        $params.NoEnumerate = $true
    }
    $parsed = ConvertFrom-Json @params
    $isList = $parsed -is [System.Collections.IEnumerable] -and $parsed -isnot [string] -and $parsed -isnot [System.Management.Automation.PSCustomObject]
    if ($isList) { return ,$parsed }
    return $parsed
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

    # PowerShell 7 PSCustomObject implements IEnumerable. Copy note properties first
    # so an object does not collapse into a list on Linux.
    $hasNotes = $false
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -eq 'NoteProperty') { $hasNotes = $true; break }
    }
    if ($hasNotes) {
        $map = @{}
        foreach ($prop in $Object.PSObject.Properties) {
            if ($prop.MemberType -ne 'NoteProperty') { continue }
            $map[$prop.Name] = ConvertTo-PlainMap $prop.Value
        }
        return $map
    }

    if ($Object -is [System.Collections.IEnumerable]) {
        $list = New-Object System.Collections.ArrayList
        foreach ($item in $Object) { [void]$list.Add((ConvertTo-PlainMap $item)) }
        return $list
    }

    return [string]$Object
}

function ConvertTo-UtcTimestamp {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) {
        return [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    $parsed = [DateTimeOffset]::MinValue
    $ok = [DateTimeOffset]::TryParse(
        $Value,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::RoundtripKind,
        [ref]$parsed
    )
    if (-not $ok) {
        throw "CollectedAt is not a timestamp: $Value"
    }
    return $parsed.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ')
}

function Get-RepoRelativePath {
    param([string]$RepoRoot, [string]$Full)
    try {
        $root = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
        $target = [System.IO.Path]::GetFullPath($Full)
        $prefix = $root + [System.IO.Path]::DirectorySeparatorChar
        if ($target.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            return $target.Substring($prefix.Length).Replace('\', '/')
        }
        return $target.Replace('\', '/')
    }
    catch {
        return $Full.Replace('\', '/')
    }
}

function New-Slug {
    param([string]$Text, [int]$MaxLength = 80)
    if ([string]::IsNullOrWhiteSpace($Text)) { return 'failure' }
    $slug = $Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $slug = $slug.Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { return 'failure' }
    if ($slug.Length -gt $MaxLength) { $slug = $slug.Substring(0, $MaxLength).Trim('-') }
    return $slug
}

function Protect-SensitiveText {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $patterns = @(
        '(?i)\bBearer\s+[A-Za-z0-9\-\._~\+\/]+=*',
        '\bghp_[A-Za-z0-9]{20,}\b',
        '\bgithub_pat_[A-Za-z0-9_]{20,}\b',
        '\bsk-[A-Za-z0-9]{16,}\b',
        '\bxox[baprs]-[A-Za-z0-9-]{10,}\b'
    )
    $result = $Text
    foreach ($pattern in $patterns) {
        $result = [regex]::Replace($result, $pattern, '[redacted]')
    }
    return $result
}

function Test-SensitiveName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    return $Name -match '(?i)(^|[^a-z])(password|passwd|pwd|secret|token|api[-_]?key|authorization|connectionstring|private[-_]?key|credential)([^a-z]|$)'
}

function Protect-SensitiveObject {
    param($Object)
    if ($null -eq $Object) { return $null }
    if ($Object -is [string]) { return (Protect-SensitiveText -Text $Object) }
    if ($Object -is [ValueType]) { return $Object }

    if ($Object -is [System.Collections.IDictionary]) {
        $map = @{}
        foreach ($key in @($Object.Keys)) {
            $name = [string]$key
            if (Test-SensitiveName -Name $name) {
                $map[$name] = '[redacted]'
            }
            else {
                $map[$name] = Protect-SensitiveObject $Object[$key]
            }
        }
        return $map
    }

    $hasNotes = $false
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -eq 'NoteProperty') { $hasNotes = $true; break }
    }
    if ($hasNotes) {
        $map = @{}
        foreach ($prop in $Object.PSObject.Properties) {
            if ($prop.MemberType -ne 'NoteProperty') { continue }
            if (Test-SensitiveName -Name $prop.Name) {
                $map[$prop.Name] = '[redacted]'
            }
            else {
                $map[$prop.Name] = Protect-SensitiveObject $prop.Value
            }
        }
        return $map
    }

    if ($Object -is [System.Collections.IEnumerable]) {
        $list = New-Object System.Collections.ArrayList
        foreach ($item in $Object) { [void]$list.Add((Protect-SensitiveObject $item)) }
        return $list
    }

    return $Object
}

function Get-FailureBlob {
    param($Failure)
    $node = Get-Field -Object $Failure -Name 'failure'
    $test = Get-Field -Object $Failure -Name 'test'
    $parts = @(
        [string](Get-Field -Object $node -Name 'message' -Default '')
        [string](Get-Field -Object $node -Name 'type' -Default '')
        [string](Get-Field -Object $node -Name 'stackTrace' -Default '')
        [string](Get-Field -Object $node -Name 'stdout' -Default '')
        [string](Get-Field -Object $node -Name 'stderr' -Default '')
        [string](Get-Field -Object $test -Name 'name' -Default '')
    )
    return ($parts -join "`n")
}

function Test-HistoryRelevant {
    param($Entry, $Failures, $ChangedFiles)
    $testName = [string](Get-Field -Object $Entry -Name 'testName' -Default '')
    if (-not [string]::IsNullOrWhiteSpace($testName)) {
        foreach ($failure in @($Failures)) {
            $name = [string](Get-Field -Object (Get-Field -Object $failure -Name 'test') -Name 'name' -Default '')
            if ($name -and $name.Equals($testName, [StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
    }

    $entryFiles = @(Get-FieldList -Object $Entry -Name 'changedFiles')
    foreach ($entryFile in $entryFiles) {
        $left = [string]$entryFile
        if ([string]::IsNullOrWhiteSpace($left)) { continue }
        foreach ($changed in @($ChangedFiles)) {
            $right = [string]$changed
            if ($right -and $left.Equals($right, [StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
    }
    return $false
}

function Get-TrustAssessment {
    param(
        $Failures,
        $Correlation,
        $History,
        [bool]$HistoryConsulted
    )

    $failureList = @($Failures)
    $hasTest = $false
    foreach ($failure in $failureList) {
        if ($null -ne $failure) { $hasTest = $true }
    }

    $hasStack = $false
    $hasLogs = $false
    $hasShot = $false
    $hasApi = $false
    $blob = ''

    foreach ($failure in $failureList) {
        if ($null -eq $failure) { continue }
        $node = Get-Field -Object $failure -Name 'failure'
        $evidence = Get-Field -Object $failure -Name 'evidence'
        $blob += (Get-FailureBlob -Failure $failure) + "`n"
        if (-not [string]::IsNullOrWhiteSpace([string](Get-Field -Object $node -Name 'stackTrace' -Default ''))) { $hasStack = $true }
        if (-not [string]::IsNullOrWhiteSpace([string](Get-Field -Object $node -Name 'stdout' -Default ''))) { $hasLogs = $true }
        if (-not [string]::IsNullOrWhiteSpace([string](Get-Field -Object $node -Name 'stderr' -Default ''))) { $hasLogs = $true }
        $logs = @(Get-FieldList -Object $evidence -Name 'logs')
        $shots = @(Get-FieldList -Object $evidence -Name 'screenshots')
        $apis = @(Get-FieldList -Object $evidence -Name 'apiResponses')
        if ($logs.Count -gt 0) { $hasLogs = $true }
        if ($shots.Count -gt 0) { $hasShot = $true }
        if ($apis.Count -gt 0) { $hasApi = $true }
    }

    $ui = $false
    if ($blob -match '(?i)locator|selector|data-testid|getByRole|getByText|getByLabel') { $ui = $true }
    foreach ($failure in $failureList) {
        $framework = [string](Get-Field -Object (Get-Field -Object $failure -Name 'test') -Name 'framework' -Default '')
        if ($framework -eq 'playwright') { $ui = $true }
    }

    $hasStatus = $blob -match '(?i)(\bHTTP\s+[1-5][0-9]{2}\b|\breceived\s+[1-5][0-9]{2}\b|\bresponse\s+[1-5][0-9]{2}\b|\bstatus(?:\s+code)?\s*[:=]?\s*[1-5][0-9]{2}\b|Internal Server Error)'
    $explicitNoHttp = $blob -match '(?i)no HTTP status'
    $httpApplicable = ($hasStatus -and -not $explicitNoHttp) -or $hasApi

    $connectivity = $blob -match '(?i)(SocketException|connection (timed out|refused|attempt failed)|ECONNREFUSED|ETIMEDOUT|downstream|NotReady)'
    $dependencies = @(Get-FieldList -Object $Correlation -Name 'dependencies')
    $depsApplicable = $connectivity -or ($dependencies.Count -gt 0)

    $configSignal = $blob -match '(?i)(environment variable|feature flag|appsettings|misconfigured|configuration key)'
    $configuration = Get-Field -Object $Correlation -Name 'configuration'
    $configApplicable = $configSignal -or ((Get-MapCount $configuration) -gt 0)

    $environment = Get-Field -Object $Correlation -Name 'environment'
    $build = Get-Field -Object $Correlation -Name 'build'
    $commit = Get-Field -Object $Correlation -Name 'commit'
    $historyItems = @()
    if ($null -ne $History) { $historyItems = @($History) }
    $historyCount = $historyItems.Count

    $checks = @(
        @{ name = 'testResult'; applicable = $true; present = $hasTest; points = 15 }
        @{ name = 'stackTrace'; applicable = $true; present = $hasStack; points = 20 }
        @{ name = 'logs'; applicable = $true; present = $hasLogs; points = 15 }
        @{ name = 'screenshot'; applicable = $ui; present = $hasShot; points = 5 }
        @{ name = 'apiResponse'; applicable = [bool]$httpApplicable; present = $hasApi; points = 10 }
        @{ name = 'environment'; applicable = $true; present = ((Get-MapCount $environment) -gt 0); points = 10 }
        @{ name = 'configuration'; applicable = [bool]$configApplicable; present = ((Get-MapCount $configuration) -gt 0); points = 5 }
        @{ name = 'build'; applicable = $true; present = ((Get-MapCount $build) -gt 0); points = 5 }
        @{ name = 'commit'; applicable = $true; present = ((Get-MapCount $commit) -gt 0); points = 15 }
        @{ name = 'dependencies'; applicable = [bool]$depsApplicable; present = ($dependencies.Count -gt 0); points = 5 }
        @{ name = 'history'; applicable = [bool]$HistoryConsulted; present = [bool]$HistoryConsulted; points = 10 }
    )

    $present = New-Object System.Collections.ArrayList
    $missing = New-Object System.Collections.ArrayList
    $notApplicable = New-Object System.Collections.ArrayList
    $earned = 0
    $max = 0
    foreach ($check in $checks) {
        if (-not $check.applicable) {
            [void]$notApplicable.Add($check.name)
            continue
        }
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
        evidenceScore           = $score
        band                    = $band
        presentEvidence         = $present
        missingEvidence         = $missing
        notApplicableEvidence   = $notApplicable
        similarFailureCount     = $historyCount
        humanApprovalRequired   = $true
        proceedToClassification = ($score -ge 50)
    }
}

function Test-WholeNumber {
    param($Value)
    if ($null -eq $Value -or $Value -is [string] -or $Value -is [bool]) { return $false }
    $number = 0.0
    $ok = [double]::TryParse(
        [string]$Value,
        [System.Globalization.NumberStyles]::Integer,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [ref]$number
    )
    return $ok
}

function Test-FailureEvidenceBundle {
    param($Bundle)
    $errors = New-Object System.Collections.Generic.List[string]

    if ($null -eq $Bundle) {
        $errors.Add('Bundle is empty.')
        return $errors
    }

    $version = [string](Get-Field -Object $Bundle -Name 'schemaVersion' -Default '')
    if ($version -ne '1.1') { $errors.Add("schemaVersion must be 1.1 (found '$version').") }

    foreach ($name in @('id', 'collectedAt')) {
        $value = [string](Get-Field -Object $Bundle -Name $name -Default '')
        if ([string]::IsNullOrWhiteSpace($value)) { $errors.Add("$name is required.") }
    }

    $failures = @(Get-FieldList -Object $Bundle -Name 'failures')
    if ($failures.Count -eq 0) { $errors.Add('failures must contain at least one test.') }

    $ids = @{}
    foreach ($failure in $failures) {
        if ($null -eq $failure) {
            $errors.Add('failures contains a null entry.')
            continue
        }
        $id = [string](Get-Field -Object $failure -Name 'id' -Default '')
        if ([string]::IsNullOrWhiteSpace($id)) { $errors.Add('Each failure needs an id.') }
        elseif ($ids.ContainsKey($id)) { $errors.Add("Duplicate failure id: $id") }
        else { $ids[$id] = $true }

        $test = Get-Field -Object $failure -Name 'test'
        $name = [string](Get-Field -Object $test -Name 'name' -Default '')
        $framework = [string](Get-Field -Object $test -Name 'framework' -Default '')
        if ([string]::IsNullOrWhiteSpace($name)) { $errors.Add('Each failure needs test.name.') }
        if ([string]::IsNullOrWhiteSpace($framework)) { $errors.Add("Failure '$name' needs test.framework.") }

        $node = Get-Field -Object $failure -Name 'failure'
        $message = [string](Get-Field -Object $node -Name 'message' -Default '')
        if ([string]::IsNullOrWhiteSpace($message)) { $errors.Add("Failure '$name' needs failure.message.") }
    }

    $trust = Get-Field -Object $Bundle -Name 'trust'
    if ($null -eq $trust) {
        $errors.Add('trust is required.')
    }
    else {
        $score = Get-Field -Object $trust -Name 'evidenceScore'
        if (-not (Test-WholeNumber $score)) { $errors.Add('trust.evidenceScore must be an integer.') }
        else {
            $scoreNumber = [int]$score
            if ($scoreNumber -lt 0 -or $scoreNumber -gt 100) { $errors.Add('trust.evidenceScore must be between 0 and 100.') }
        }
        $band = [string](Get-Field -Object $trust -Name 'band' -Default '')
        if ($band -notin @('low', 'medium', 'high')) { $errors.Add("trust.band must be low, medium, or high (found '$band').") }
        $approval = Get-Field -Object $trust -Name 'humanApprovalRequired'
        if ($approval -ne $true) { $errors.Add('trust.humanApprovalRequired must be true.') }
        foreach ($listName in @('presentEvidence', 'missingEvidence', 'notApplicableEvidence')) {
            $list = Get-Field -Object $trust -Name $listName
            if ($null -eq $list) { $errors.Add("trust.$listName is required.") }
        }
    }

    $run = Get-Field -Object $Bundle -Name 'run'
    if ($null -eq $run) { $errors.Add('run is required.') }
    else {
        foreach ($name in @('tests', 'failures', 'errors', 'skipped')) {
            if (-not (Test-WholeNumber (Get-Field -Object $run -Name $name))) {
                $errors.Add("run.$name must be an integer.")
            }
        }
    }

    $allowedKinds = @(
        'junit', 'playwright', 'log', 'environment', 'configuration', 'build',
        'git', 'history', 'screenshot', 'dependency', 'api-response', 'generic-json'
    )
    foreach ($source in @(Get-FieldList -Object $Bundle -Name 'sources')) {
        $kind = [string](Get-Field -Object $source -Name 'kind' -Default '')
        if ($kind -notin $allowedKinds) { $errors.Add("Unknown source kind '$kind'.") }
    }

    foreach ($entry in @(Get-FieldList -Object $Bundle -Name 'history')) {
        if ($null -eq $entry) { continue }
        $entryId = [string](Get-Field -Object $entry -Name 'id' -Default '')
        $entryName = [string](Get-Field -Object $entry -Name 'testName' -Default '')
        if ([string]::IsNullOrWhiteSpace($entryId) -or [string]::IsNullOrWhiteSpace($entryName)) {
            $errors.Add('Each history entry needs an id and a testName.')
        }
    }

    if ($null -eq (Get-Field -Object $Bundle -Name 'warnings')) { $errors.Add('warnings is required.') }
    if ($null -eq (Get-Field -Object $Bundle -Name 'sharedEvidence')) { $errors.Add('sharedEvidence is required.') }
    $consulted = Get-Field -Object $Bundle -Name 'historyConsulted'
    if ($consulted -isnot [bool]) { $errors.Add('historyConsulted must be true or false.') }

    return $errors
}
