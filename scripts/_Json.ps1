# Shared JSON helpers for Windows PowerShell 5.1 (no JavaScriptSerializer).
# PowerShell wrappers on .NET objects create circular graphs; this encoder
# only walks dictionaries, lists, and NoteProperty objects.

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
    $names = New-Object System.Collections.ArrayList
    if ($null -eq $Object) { return $names }
    foreach ($prop in $Object.PSObject.Properties) {
        if ($prop.MemberType -eq 'NoteProperty') {
            [void]$names.Add($prop.Name)
        }
    }
    return $names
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
        Write-JsonString -Value $Object.ToUniversalTime().ToString('o') -Builder $Builder
        return
    }

    if ($Object -is [System.Xml.XmlNode]) {
        Write-JsonString -Value $Object.InnerText -Builder $Builder
        return
    }

    $pad = '  ' * $Indent
    $padInner = '  ' * ($Indent + 1)

    if ($Object -is [System.Collections.IDictionary]) {
        [void]$Builder.Append('{')
        $keys = @($Object.Keys)
        if ($keys.Count -eq 0) {
            [void]$Builder.Append('}')
            return
        }
        [void]$Builder.Append("`r`n")
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $key = [string]$keys[$i]
            [void]$Builder.Append($padInner)
            Write-JsonString -Value $key -Builder $Builder
            [void]$Builder.Append(': ')
            Write-JsonNode -Object $Object[$keys[$i]] -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $keys.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append("`r`n")
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append('}')
        return
    }

    $noteNames = @(Get-JsonNoteNames -Object $Object)
    $isEnumerable = ($Object -is [System.Collections.IEnumerable] -and -not ($Object -is [string]))

    if ($noteNames.Count -gt 0 -and -not $isEnumerable) {
        [void]$Builder.Append('{')
        if ($noteNames.Count -eq 0) {
            [void]$Builder.Append('}')
            return
        }
        [void]$Builder.Append("`r`n")
        for ($i = 0; $i -lt $noteNames.Count; $i++) {
            $name = [string]$noteNames[$i]
            [void]$Builder.Append($padInner)
            Write-JsonString -Value $name -Builder $Builder
            [void]$Builder.Append(': ')
            Write-JsonNode -Object $Object.$name -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $noteNames.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append("`r`n")
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append('}')
        return
    }

    if ($isEnumerable) {
        $items = @($Object)
        [void]$Builder.Append('[')
        if ($items.Count -eq 0) {
            [void]$Builder.Append(']')
            return
        }
        [void]$Builder.Append("`r`n")
        for ($i = 0; $i -lt $items.Count; $i++) {
            [void]$Builder.Append($padInner)
            Write-JsonNode -Object $items[$i] -Builder $Builder -Indent ($Indent + 1)
            if ($i -lt $items.Count - 1) { [void]$Builder.Append(',') }
            [void]$Builder.Append("`r`n")
        }
        [void]$Builder.Append($pad)
        [void]$Builder.Append(']')
        return
    }

    Write-JsonString -Value ([string]$Object) -Builder $Builder
}
