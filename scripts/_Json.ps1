# Shared JSON encoder for Windows PowerShell 5.1 and PowerShell 7.
# PowerShell wrappers on .NET objects create circular graphs; this encoder
# only walks dictionaries, lists, and NoteProperty objects.
# Object keys are sorted so the same bundle always serializes the same way.
# Newlines are LF so Windows and Linux produce identical bytes.

function ConvertTo-PlainJson {
    param(
        [Parameter(Mandatory = $true)]
        $InputObject
    )

    $sb = New-Object System.Text.StringBuilder
    Write-JsonNode -Object $InputObject -Builder $sb -Indent 0
    return $sb.ToString()
}

function Get-JsonNoteNames {
    param($Object)
    $names = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Object) { return $names }
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -eq 'NoteProperty') {
            $names.Add([string]$prop.Name)
        }
    }
    return $names
}

function Get-SortedKeys {
    param([string[]]$Keys)
    $copy = @($Keys)
    [Array]::Sort($copy, [StringComparer]::Ordinal)
    return $copy
}

function Write-JsonString {
    param([string]$Value, [System.Text.StringBuilder]$Builder)

    [void]$Builder.Append('"')
    if ($null -ne $Value) {
        foreach ($ch in $Value.ToCharArray()) {
            $code = [int]$ch
            switch ($code) {
                34 { [void]$Builder.Append('\"') }
                92 { [void]$Builder.Append('\\') }
                8  { [void]$Builder.Append('\b') }
                12 { [void]$Builder.Append('\f') }
                10 { [void]$Builder.Append('\n') }
                13 { [void]$Builder.Append('\r') }
                9  { [void]$Builder.Append('\t') }
                default {
                    if ($code -lt 32) {
                        [void]$Builder.Append(('\u{0:x4}' -f $code))
                    }
                    else {
                        [void]$Builder.Append($ch)
                    }
                }
            }
        }
    }
    [void]$Builder.Append('"')
}

function Write-JsonNode {
    param(
        $Object,
        [System.Text.StringBuilder]$Builder,
        [int]$Indent
    )

    if ($null -eq $Object) {
        [void]$Builder.Append('null')
        return
    }

    if ($Object -is [string]) {
        Write-JsonString -Value $Object -Builder $Builder
        return
    }

    if ($Object -is [bool]) {
        if ($Object) { [void]$Builder.Append('true') } else { [void]$Builder.Append('false') }
        return
    }

    if ($Object -is [byte] -or $Object -is [int16] -or $Object -is [uint16] -or
        $Object -is [int] -or $Object -is [uint32] -or $Object -is [long] -or $Object -is [uint64] -or
        $Object -is [decimal] -or $Object -is [double] -or $Object -is [float] -or $Object -is [single]) {
        [void]$Builder.Append(($Object.ToString([System.Globalization.CultureInfo]::InvariantCulture)))
        return
    }

    if ($Object -is [datetime]) {
        Write-JsonString -Value $Object.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') -Builder $Builder
        return
    }

    if ($Object -is [System.Xml.XmlNode]) {
        Write-JsonString -Value $Object.InnerText -Builder $Builder
        return
    }

    $pad = '  ' * $Indent
    $padInner = '  ' * ($Indent + 1)
    $newline = "`n"

    # PSCustomObject implements IEnumerable on PowerShell 7. Note properties
    # must win, or a bundle serializes as an array on Linux and an object on Windows.
    $noteNames = @(Get-JsonNoteNames -Object $Object)
    $isDictionary = $Object -is [System.Collections.IDictionary]
    if ($noteNames.Count -gt 0 -and -not $isDictionary) {
        $names = @(Get-SortedKeys -Keys $noteNames)
        [void]$Builder.Append('{')
        if ($names.Count -eq 0) {
            [void]$Builder.Append('}')
            return
        }
        [void]$Builder.Append($newline)
        for ($i = 0; $i -lt $names.Count; $i++) {
            $name = [string]$names[$i]
            [void]$Builder.Append($padInner)
            Write-JsonString -Value $name -Builder $Builder
            [void]$Builder.Append(': ')
            Write-JsonNode -Object $Object.$name -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $names.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append($newline)
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append('}')
        return
    }

    if ($isDictionary) {
        $keys = @(Get-SortedKeys -Keys @($Object.Keys | ForEach-Object { [string]$_ }))
        [void]$Builder.Append('{')
        if ($keys.Count -eq 0) {
            [void]$Builder.Append('}')
            return
        }
        [void]$Builder.Append($newline)
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $key = [string]$keys[$i]
            [void]$Builder.Append($padInner)
            Write-JsonString -Value $key -Builder $Builder
            [void]$Builder.Append(': ')
            Write-JsonNode -Object $Object[$key] -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $keys.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append($newline)
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append('}')
        return
    }

    $isEnumerable = ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string]))
    if ($isEnumerable) {
        $items = @($Object)
        [void]$Builder.Append('[')
        if ($items.Count -eq 0) {
            [void]$Builder.Append(']')
            return
        }
        [void]$Builder.Append($newline)
        for ($i = 0; $i -lt $items.Count; $i++) {
            [void]$Builder.Append($padInner)
            Write-JsonNode -Object $items[$i] -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $items.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append($newline)
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append(']')
        return
    }

    Write-JsonString -Value ([string]$Object) -Builder $Builder
}
