param([Parameter(Mandatory=$true, Position=0)][string] $InputPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Read-Number($value, [string]$name) {
    if ($value -isnot [int] -and $value -isnot [long] -and $value -isnot [double]) {
        throw "$name must be a JSON number"
    }
    $number = [double]$value
    if (-not [double]::IsFinite($number)) { throw "$name must be finite" }
    return $number
}
function Read-WholeNumber($value, [string]$name, [long]$minimum, [long]$maximum) {
    $number = Read-Number $value $name
    if ($number -ne [Math]::Truncate($number) -or $number -lt $minimum -or $number -gt $maximum) {
        throw "$name must be a whole number between $minimum and $maximum"
    }
    return [long]$number
}

function Round-Distance([double] $Distance, [int] $Precision) {
    $rounded = [Math]::Round($Distance, $Precision, [MidpointRounding]::AwayFromZero)
    if ($rounded -eq 0 -and $Distance -gt 0) { return $Distance }
    return $rounded
}

function Invoke-Analysis($data) {
    $length = Read-Number $data['scale_length_mm'] 'scale_length_mm'
    if ($length -le 0 -or $length -gt 2000) { throw 'scale_length_mm must be positive and at most 2000' }
    $first = Read-WholeNumber $data['first_fret'] 'first_fret' 1 48
    $last = Read-WholeNumber $data['last_fret'] 'last_fret' $first 48
    $precision = if ($data.Contains('precision_decimals')) {
        [int](Read-WholeNumber $data['precision_decimals'] 'precision_decimals' 0 9)
    } else { 3 }
    $frets = @(foreach ($fret in $first..$last) {
        $remainingRatio = [Math]::Pow(2, -$fret / 12)
        $precedingRatio = [Math]::Pow(2, (1 - $fret) / 12)
        [ordered]@{
            fret = $fret
            from_nut_mm = Round-Distance ($length * (1 - $remainingRatio)) $precision
            from_previous_mm = Round-Distance ($length * ($precedingRatio - $remainingRatio)) $precision
            speaking_length_mm = Round-Distance ($length * $remainingRatio) $precision
        }
    })
    return [ordered]@{ scale_length_mm = $length; frets = $frets; precision_decimals = $precision }
}

try {
    $payload = Get-Content -LiteralPath $InputPath -Raw | ConvertFrom-Json -AsHashtable
    if ($payload -isnot [System.Collections.IDictionary]) { throw 'Input must be a JSON object' }
    Invoke-Analysis $payload | ConvertTo-Json -Depth 30 -Compress
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
