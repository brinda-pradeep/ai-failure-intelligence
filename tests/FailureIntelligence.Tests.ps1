Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

BeforeAll {
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    $script:Collector = Join-Path $script:RepoRoot 'scripts\Get-FailureEvidence.ps1'
    $script:Prompts = Join-Path $script:RepoRoot 'scripts\Generate-DiagnosticPrompts.ps1'
    $script:SaveHistory = Join-Path $script:RepoRoot 'scripts\Save-DiagnosisHistory.ps1'
    $script:History = Join-Path $script:RepoRoot 'examples\history\similar-failures.json'
    $script:TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('afi-tests-' + [guid]::NewGuid().ToString('n'))
    New-Item -ItemType Directory -Path $script:TempRoot | Out-Null

    function script:Get-NormalizedText {
        param([string]$Path)
        return (([System.IO.File]::ReadAllText($Path) -replace "`r`n", "`n").Trim())
    }

    function script:Read-BundleFile {
        param([string]$Path)
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        $params = @{ InputObject = $raw }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('NoEnumerate')) {
            $params.NoEnumerate = $true
        }
        $parsed = ConvertFrom-Json @params
        $isList = $parsed -is [System.Collections.IEnumerable] -and $parsed -isnot [string] -and $parsed -isnot [System.Management.Automation.PSCustomObject]
        if ($isList) { return ,$parsed }
        return $parsed
    }

    function script:Test-SingleValue {
        param($Value)
        if ($null -eq $Value) { return $true }
        if ($Value -is [string]) { return $true }
        if ($Value -is [System.Management.Automation.PSCustomObject]) { return $true }
        return -not ($Value -is [System.Collections.IEnumerable])
    }

    function script:Get-ItemCount {
        param($Value)
        if ($null -eq $Value) { return 0 }
        if (Test-SingleValue $Value) { return 1 }
        return @($Value).Count
    }

    function script:Get-FirstItem {
        param($Value)
        if (Test-SingleValue $Value) { return $Value }
        return @($Value)[0]
    }

    function script:Invoke-Collector {
        param(
            [string]$ArtifactPath,
            [string]$OutputPath,
            [string]$HistoryPath,
            [string]$CollectedAt = '2026-09-04T00:00:00Z',
            [string]$GitPath
        )
        $params = @{
            ArtifactPath = $ArtifactPath
            OutputPath   = $OutputPath
            CollectedAt  = $CollectedAt
        }
        if ($HistoryPath) { $params.HistoryPath = $HistoryPath }
        if ($GitPath) { $params.GitPath = $GitPath }
        & $script:Collector @params
    }
}

AfterAll {
    if ($script:TempRoot -and (Test-Path -LiteralPath $script:TempRoot)) {
        Remove-Item -LiteralPath $script:TempRoot -Recurse -Force
    }
}

Describe 'Get-FailureEvidence' {
    It 'does not attach the sample history unless asked' {
        $out = Join-Path $script:TempRoot 'no-history.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'examples\product-api-500') -OutputPath $out | Out-Null
        $bundle = Read-BundleFile $out
        $bundle.historyConsulted | Should -BeFalse
        (Get-ItemCount $bundle.history) | Should -Be 0
        $bundle.trust.notApplicableEvidence | Should -Contain 'history'
    }

    It 'attaches only the history row that matches the failing test' {
        $manifest = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'examples\manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($example in @($manifest)) {
            $out = Join-Path $script:TempRoot ($example.name + '-history.json')
            Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot "examples\$($example.name)") -OutputPath $out -HistoryPath $script:History -CollectedAt $example.collectedAt | Out-Null
            $bundle = Read-BundleFile $out
            $bundle.historyConsulted | Should -BeTrue
            (Get-ItemCount $bundle.history) | Should -Be 1
            (Get-FirstItem $bundle.history).id | Should -Be $example.historyId
            $bundle.schemaVersion | Should -Be '1.1'
        }
    }

    It 'keeps suite totals and ignores signals that do not apply' {
        $out = Join-Path $script:TempRoot 'product.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'examples\product-api-500') -OutputPath $out -HistoryPath $script:History -CollectedAt '2026-09-04T15:12:16Z' | Out-Null
        $bundle = Read-BundleFile $out
        $bundle.run.tests | Should -Be 3
        $bundle.run.failures | Should -Be 1
        $bundle.run.errors | Should -Be 0
        $bundle.trust.evidenceScore | Should -Be 100
        $bundle.trust.notApplicableEvidence | Should -Contain 'screenshot'
        $bundle.trust.notApplicableEvidence | Should -Contain 'configuration'
        $bundle.trust.notApplicableEvidence | Should -Contain 'dependencies'
        $bundle.trust.missingEvidence | Should -Not -Contain 'screenshot'
        (Get-FirstItem $bundle.failures).test.durationMs | Should -Be 6441
    }

    It 'parses JUnit durations with invariant culture' {
        $previous = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $previousUi = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        try {
            $german = [System.Globalization.CultureInfo]::GetCultureInfo('de-DE')
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $german
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = $german
            $out = Join-Path $script:TempRoot 'culture.json'
            Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'examples\product-api-500') -OutputPath $out -CollectedAt '2026-09-04T15:12:16Z' | Out-Null
            $bundle = Read-BundleFile $out
            (Get-FirstItem $bundle.failures).test.durationMs | Should -Be 6441
        }
        finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previous
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = $previousUi
        }
    }

    It 'counts an infrastructure error separately from assertion failures' {
        $out = Join-Path $script:TempRoot 'infra.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'examples\infrastructure-runner-offline') -OutputPath $out -HistoryPath $script:History -CollectedAt '2026-09-04T19:12:09Z' | Out-Null
        $bundle = Read-BundleFile $out
        $bundle.run.tests | Should -Be 1
        $bundle.run.failures | Should -Be 0
        $bundle.run.errors | Should -Be 1
        (Get-FirstItem $bundle.failures).test.status | Should -Be 'error'
    }

    It 'records the Playwright attempt and screenshot on the failing test' {
        $out = Join-Path $script:TempRoot 'locator.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'examples\test-stale-locator') -OutputPath $out -HistoryPath $script:History -CollectedAt '2026-09-04T16:04:44Z' | Out-Null
        $bundle = Read-BundleFile $out
        $failure = Get-FirstItem $bundle.failures
        $failure.test.framework | Should -Be 'playwright'
        $failure.test.attempt | Should -Be 1
        $failure.test.file | Should -Be 'e2e/checkout.spec.ts'
        (Get-ItemCount $failure.evidence.screenshots) | Should -Be 1
        $bundle.run.tests | Should -Be 1
        $bundle.run.failures | Should -Be 1
        $bundle.trust.notApplicableEvidence | Should -Contain 'apiResponse'
    }

    It 'collects screenshot files from the drop and attributes them by test name' {
        $drop = Join-Path $script:TempRoot 'shot-drop'
        New-Item -ItemType Directory -Path $drop | Out-Null
        Copy-Item (Join-Path $script:RepoRoot 'tests\fixtures\two-failures\junit.xml') (Join-Path $drop 'junit.xml')
        $png = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        [System.IO.File]::WriteAllBytes((Join-Path $drop 'creates_order_returns_created-failed.png'), $png)
        [System.IO.File]::WriteAllBytes((Join-Path $drop 'unrelated.png'), $png)
        $out = Join-Path $script:TempRoot 'shots.json'
        Invoke-Collector -ArtifactPath $drop -OutputPath $out | Out-Null
        $bundle = Read-BundleFile $out
        $order = @($bundle.failures | Where-Object { $_.test.name -eq 'creates_order_returns_created' })[0]
        $list = @($bundle.failures | Where-Object { $_.test.name -eq 'lists_orders_returns_200' })[0]
        (Get-ItemCount $order.evidence.screenshots) | Should -Be 1
        (Get-FirstItem $order.evidence.screenshots).path | Should -Be 'creates_order_returns_created-failed.png'
        (Get-ItemCount $list.evidence.screenshots) | Should -Be 0
        (Get-ItemCount $bundle.sharedEvidence.screenshots) | Should -Be 1
        @($bundle.sources | Where-Object { $_.kind -eq 'screenshot' }).Count | Should -Be 2
    }

    It 'keeps a Playwright attachment and the same drop file as one screenshot' {
        $drop = Join-Path $script:TempRoot 'pw-shot'
        New-Item -ItemType Directory -Path $drop | Out-Null
        Copy-Item (Join-Path $script:RepoRoot 'examples\test-stale-locator\*') $drop
        $shotDir = Join-Path $drop 'test-results\checkout-submits-checkout-order'
        New-Item -ItemType Directory -Path $shotDir -Force | Out-Null
        $png = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        [System.IO.File]::WriteAllBytes((Join-Path $shotDir 'test-failed-1.png'), $png)
        $out = Join-Path $script:TempRoot 'pw-shot.json'
        Invoke-Collector -ArtifactPath $drop -OutputPath $out -CollectedAt '2026-09-04T16:04:44Z' | Out-Null
        $bundle = Read-BundleFile $out
        $failure = Get-FirstItem $bundle.failures
        (Get-ItemCount $failure.evidence.screenshots) | Should -Be 1
        (Get-FirstItem $failure.evidence.screenshots).path | Should -Be 'test-results/checkout-submits-checkout-order/test-failed-1.png'
        @($bundle.sources | Where-Object { $_.kind -eq 'screenshot' }).Count | Should -Be 1
    }

    It 'stores a CRLF log excerpt with LF newlines' {
        $drop = Join-Path $script:TempRoot 'crlf-log'
        New-Item -ItemType Directory -Path $drop | Out-Null
        Copy-Item (Join-Path $script:RepoRoot 'tests\fixtures\low-score\junit.xml') (Join-Path $drop 'junit.xml')
        [System.IO.File]::WriteAllText((Join-Path $drop 'execution.log'), "alpha`r`nbeta`r`n")
        $out = Join-Path $script:TempRoot 'crlf.json'
        Invoke-Collector -ArtifactPath $drop -OutputPath $out | Out-Null
        $bundle = Read-BundleFile $out
        $failure = Get-FirstItem $bundle.failures
        $log = Get-FirstItem $failure.evidence.logs
        $log.excerpt | Should -Be "alpha`nbeta"
        $log.excerpt | Should -Not -Match "`r"
    }

    It 'attributes a shared log and API body to the matching failure only' {
        $out = Join-Path $script:TempRoot 'two.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'tests\fixtures\two-failures') -OutputPath $out | Out-Null
        $bundle = Read-BundleFile $out
        $order = @($bundle.failures | Where-Object { $_.test.name -eq 'creates_order_returns_created' })[0]
        $list = @($bundle.failures | Where-Object { $_.test.name -eq 'lists_orders_returns_200' })[0]
        (Get-ItemCount $order.evidence.apiResponses) | Should -Be 1
        (Get-ItemCount $order.evidence.logs) | Should -Be 1
        (Get-ItemCount $list.evidence.apiResponses) | Should -Be 0
        (Get-ItemCount $list.evidence.logs) | Should -Be 0
        (Get-ItemCount $bundle.sharedEvidence.apiResponses) | Should -Be 0
        (Get-ItemCount $bundle.sharedEvidence.logs) | Should -Be 0
    }

    It 'gives colliding test names distinct ids' {
        $out = Join-Path $script:TempRoot 'dup.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'tests\fixtures\duplicate-name') -OutputPath $out | Out-Null
        $bundle = Read-BundleFile $out
        $ids = @($bundle.failures | ForEach-Object { $_.id })
        $ids.Count | Should -Be 2
        $ids[0] | Should -Not -Be $ids[1]
    }

    It 'redacts tokens in environment values and logs' {
        $out = Join-Path $script:TempRoot 'secret.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'tests\fixtures\secret-env') -OutputPath $out | Out-Null
        $raw = [System.IO.File]::ReadAllText($out)
        $raw | Should -Not -Match 'ghp_'
        $raw | Should -Not -Match 'abcdefghijklmnop123456'
        $bundle = Read-BundleFile $out
        $bundle.correlation.environment.API_TOKEN | Should -Be '[redacted]'
        $bundle.correlation.environment.CI | Should -Be 'true'
    }

    It 'reports an XML parse failure instead of claiming there were no files' {
        $out = Join-Path $script:TempRoot 'bad.json'
        $failed = $false
        try {
            Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'tests\fixtures\bad-xml') -OutputPath $out | Out-Null
        }
        catch {
            $failed = $true
            $_.Exception.Message | Should -Match 'Failed to parse XML'
        }
        $failed | Should -BeTrue
        Test-Path -LiteralPath $out | Should -BeFalse
    }

    It 'correlates the build sourceVersion when HEAD has moved on' {
        $git = Get-Command git -ErrorAction SilentlyContinue
        if (-not $git) {
            Set-ItResult -Skipped -Because 'git is not installed'
            return
        }

        $root = Join-Path $script:TempRoot 'repo'
        New-Item -ItemType Directory -Path $root | Out-Null
        $drop = Join-Path $root 'drop'
        New-Item -ItemType Directory -Path $drop | Out-Null
        Push-Location $root
        try {
            & git init -q
            Set-Content -LiteralPath (Join-Path $root 'src.txt') -Value 'first' -Encoding ascii
            & git add -- 'src.txt'
            & git -c user.email=test@example.com -c user.name=Test commit -q -m 'first'
            $first = (& git rev-parse HEAD).Trim()
            Set-Content -LiteralPath (Join-Path $root 'other.txt') -Value 'second' -Encoding ascii
            & git add -- 'other.txt'
            & git -c user.email=test@example.com -c user.name=Test commit -q -m 'second'
            $build = @{
                id            = '1'
                pipeline      = 'ci'
                result        = 'failed'
                sourceBranch  = 'main'
                sourceVersion = $first
            } | ConvertTo-Json
            [System.IO.File]::WriteAllText((Join-Path $drop 'build.json'), $build)
            Copy-Item (Join-Path $script:RepoRoot 'tests\fixtures\low-score\junit.xml') (Join-Path $drop 'junit.xml')
        }
        finally {
            Pop-Location
        }

        $out = Join-Path $script:TempRoot 'git.json'
        Invoke-Collector -ArtifactPath $drop -OutputPath $out -GitPath $root | Out-Null
        $bundle = Read-BundleFile $out
        $bundle.correlation.commit.sha | Should -Be $first
        @($bundle.correlation.changedFiles) | Should -Contain 'src.txt'
        @($bundle.correlation.changedFiles) | Should -Not -Contain 'other.txt'
        ($bundle.warnings -join "`n") | Should -Match 'differs from build sourceVersion'
    }
}

Describe 'committed examples' {
    It 'matches the collector output for every manifest entry' {
        $manifest = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'examples\manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($example in @($manifest)) {
            $out = Join-Path $script:TempRoot ($example.name + '-lock.json')
            Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot "examples\$($example.name)") -OutputPath $out -HistoryPath $script:History -CollectedAt $example.collectedAt | Out-Null
            $committed = Join-Path $script:RepoRoot "failure-bundles\$($example.name).json"
            (Get-NormalizedText $out) | Should -Be (Get-NormalizedText $committed)

            $promptOut = Join-Path $script:TempRoot ($example.name + '-prompts.md')
            & $script:Prompts -EvidencePath $committed -OutputPath $promptOut
            $committedPrompt = Join-Path $script:RepoRoot "ai-prompts\$($example.name)-prompts.md"
            (Get-NormalizedText $promptOut) | Should -Be (Get-NormalizedText $committedPrompt)
        }
    }

    It 'keeps the sample bundle equal to the product bundle' {
        $product = Get-NormalizedText (Join-Path $script:RepoRoot 'failure-bundles\product-api-500.json')
        $sample = Get-NormalizedText (Join-Path $script:RepoRoot 'examples\sample-failure-evidence.json')
        $sample | Should -Be $product
    }
}

Describe 'Generate-DiagnosticPrompts' {
    It 'includes the evidence bundle once and keeps paths inside the repo' {
        $out = Join-Path $script:TempRoot 'prompts.md'
        & $script:Prompts -EvidencePath (Join-Path $script:RepoRoot 'failure-bundles\product-api-500.json') -OutputPath $out
        $text = Get-NormalizedText $out
        ([regex]::Matches($text, '"schemaVersion"')).Count | Should -Be 1
        $text | Should -Match 'failure-bundles/product-api-500.json'
        $text | Should -Not -Match '[A-Za-z]:\\'
        $text | Should -Match 'paste Stage 1 assistant output here'
    }

    It 'embeds an approved stage file' {
        $stage = Join-Path $script:TempRoot 'stage1.md'
        [System.IO.File]::WriteAllText($stage, 'APPROVED AUDIT')
        $out = Join-Path $script:TempRoot 'chained.md'
        & $script:Prompts -EvidencePath (Join-Path $script:RepoRoot 'failure-bundles\product-api-500.json') -Stage1Path $stage -OutputPath $out
        $text = Get-NormalizedText $out
        $text | Should -Match 'APPROVED AUDIT'
        $text | Should -Not -Match 'paste Stage 1 assistant output here'
    }

    It 'refuses a low-scoring bundle unless forced' {
        $bundle = Join-Path $script:TempRoot 'low.json'
        Invoke-Collector -ArtifactPath (Join-Path $script:RepoRoot 'tests\fixtures\low-score') -OutputPath $bundle -CollectedAt '2026-09-04T00:00:00Z' | Out-Null
        $parsed = Read-BundleFile $bundle
        $parsed.trust.band | Should -Be 'low'
        $parsed.trust.proceedToClassification | Should -BeFalse

        $out = Join-Path $script:TempRoot 'low-prompts.md'
        $failed = $false
        try {
            & $script:Prompts -EvidencePath $bundle -OutputPath $out
        }
        catch {
            $failed = $true
            $_.Exception.Message | Should -Match '-Force'
        }
        $failed | Should -BeTrue

        & $script:Prompts -EvidencePath $bundle -OutputPath $out -Force
        Test-Path -LiteralPath $out | Should -BeTrue
    }
}

Describe 'Save-DiagnosisHistory' {
    It 'requires an explicit approval and an accepted verdict' {
        $diagnosis = Join-Path $script:TempRoot 'diagnosis.json'
        $history = Join-Path $script:TempRoot 'saved-history.json'
        $document = @{
            verdict         = 'approve-for-engineer-review'
            primaryCategory = 'product'
            testName        = 'creates_order_returns_created'
            failureId       = 'orders-api-tests-checkouttests-creates-order-returns-created'
            bundleId        = 'product-api-500'
            summary         = 'OrderService threw on an empty pricing quote.'
            nextAction      = 'fix-product'
            changedFiles    = @('src/Orders/OrderService.cs')
            date            = '2026-09-05T12:00:00Z'
        } | ConvertTo-Json
        [System.IO.File]::WriteAllText($diagnosis, $document)

        $denied = $false
        try {
            & $script:SaveHistory -DiagnosisPath $diagnosis -HistoryPath $history
        }
        catch {
            $denied = $true
            $_.Exception.Message | Should -Match 'Approve'
        }
        $denied | Should -BeTrue
        Test-Path -LiteralPath $history | Should -BeFalse

        & $script:SaveHistory -DiagnosisPath $diagnosis -HistoryPath $history -BundlePath (Join-Path $script:RepoRoot 'failure-bundles\product-api-500.json') -Approve
        $saved = Read-BundleFile $history
        (Get-FirstItem $saved).category | Should -Be 'product'
        (Get-FirstItem $saved).testName | Should -Be 'creates_order_returns_created'
        (Get-FirstItem $saved).date | Should -Be '2026-09-05T12:00:00Z'

        & $script:SaveHistory -DiagnosisPath $diagnosis -HistoryPath $history -Approve
        (Get-ItemCount (Read-BundleFile $history)) | Should -Be 1

        $rejected = Join-Path $script:TempRoot 'rejected.json'
        [System.IO.File]::WriteAllText($rejected, (@{
            verdict         = 'reject-as-unsupported'
            primaryCategory = 'product'
            testName        = 'creates_order_returns_created'
            summary         = 'no'
            nextAction      = 'fix-product'
        } | ConvertTo-Json))
        $blocked = $false
        try {
            & $script:SaveHistory -DiagnosisPath $rejected -HistoryPath $history -Approve
        }
        catch {
            $blocked = $true
        }
        $blocked | Should -BeTrue
        (Get-ItemCount (Read-BundleFile $history)) | Should -Be 1
    }

    AfterAll {
        if (Test-Path -LiteralPath $script:TempRoot) {
            Remove-Item -LiteralPath $script:TempRoot -Recurse -Force
        }
    }
}
