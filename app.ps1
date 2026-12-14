param([Parameter(Mandatory=$true, Position=0)][string] $InputPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Read-ClockTime($value, [string] $label) {
    $clock = [DateTime]::MinValue
    if ($value -isnot [string] -or ![DateTime]::TryParseExact(
        $value, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::None, [ref]$clock)) {
        throw "$label must use yyyy-MM-dd HH:mm"
    }
    $clock
}

function Invoke-Analysis($data) {
    if ($data['shifts'] -isnot [array]) { throw 'Supply a list of shifts' }
    $periods = @(for ($i = 0; $i -lt $data.shifts.Count; $i++) {
        $shift = $data.shifts[$i]
        $number = $i + 1
        if ($shift -isnot [array] -or $shift.Count -ne 2) { throw "Shift $number needs a start and an end" }
        $from = Read-ClockTime $shift[0] "Shift $number start"
        $until = Read-ClockTime $shift[1] "Shift $number end"
        if ($until -le $from) { throw "Shift $number must end after it starts" }
        [pscustomobject]@{Start=$from; End=$until; Number=$number}
    })
    $sorted = @($periods | Sort-Object Start)
    for ($i = 1; $i -lt $sorted.Count; $i++) {
        if ($sorted[$i].Start -lt $sorted[$i - 1].End) {
            throw "Shifts $($sorted[$i - 1].Number) and $($sorted[$i].Number) overlap"
        }
    }

    $totals = [ordered]@{}
    $weekTotals = [ordered]@{}
    $total = 0L
    foreach ($period in $sorted) {
        $cursor = $period.Start
        while ($cursor -lt $period.End) {
            $end = $period.End
            if ($cursor.Date -lt $end.Date) { $end = $cursor.Date.AddDays(1) }
            $date = $cursor.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
            $weekYear = [Globalization.ISOWeek]::GetYear($cursor)
            $weekNumber = [Globalization.ISOWeek]::GetWeekOfYear($cursor)
            $week = [string]::Format([Globalization.CultureInfo]::InvariantCulture,
                '{0:D4}-W{1:D2}', $weekYear, $weekNumber)
            $minutes = [long]($end - $cursor).TotalMinutes
            $totals[$date] = [long]$totals[$date] + $minutes
            $weekTotals[$week] = [long]$weekTotals[$week] + $minutes
            $total += $minutes
            $cursor = $end
        }
    }
    $days = @(foreach ($date in $totals.Keys) { [ordered]@{date=$date;minutes=$totals[$date]} })
    $weeks = @(foreach ($week in $weekTotals.Keys) { [ordered]@{week=$week;minutes=$weekTotals[$week]} })
    return [ordered]@{days=$days;total_minutes=$total;weeks=$weeks}
}

try {
    $payload = Get-Content -LiteralPath $InputPath -Raw | ConvertFrom-Json -AsHashtable
    if ($payload -isnot [System.Collections.IDictionary]) { throw 'Input must be a JSON object' }
    Invoke-Analysis $payload | ConvertTo-Json -Depth 30 -Compress
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
