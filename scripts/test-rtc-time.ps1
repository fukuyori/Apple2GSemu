#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'rtc-time.ps1')
$checks = 0

function Assert-RtcSeconds {
    param([datetime]$Date, [uint32]$Expected, [string]$Case)
    $actual = ConvertTo-RtcSeconds -LocalDateTime $Date
    if ($actual -isnot [uint32] -or $actual -ne $Expected) {
        throw "$Case expected uint32 $Expected, received $actual ($($actual.GetType().FullName))."
    }
    $script:checks++
}

# Fixed calendar facts, independent of the implementation's epoch subtraction.
Assert-RtcSeconds ([datetime]::new(1904,1,1)) 0 '1904 epoch'
Assert-RtcSeconds ([datetime]::new(1904,1,2)) 86400 'One day'
Assert-RtcSeconds ([datetime]::new(1904,2,29)) 5097600 '1904 leap day'
Assert-RtcSeconds ([datetime]::new(1904,3,1)) 5184000 'After leap day'
Assert-RtcSeconds ([datetime]::new(1905,1,1)) 31622400 '1904 has 366 days'
Assert-RtcSeconds ([datetime]::new(1970,1,1)) 2082844800 'Unix epoch offset'

$wrap = [datetime]::new(2040,2,6,6,28,16)
Assert-RtcSeconds ($wrap.AddSeconds(-1)) ([uint32]::MaxValue) 'Before 32-bit wrap'
Assert-RtcSeconds $wrap 0 '32-bit wrap'
Assert-RtcSeconds ($wrap.AddSeconds(1)) 1 'After 32-bit wrap'

# Truncate fractions, including precision-sensitive dates near the wrap.
$epoch = [datetime]::new(1904,1,1)
Assert-RtcSeconds ($epoch.AddTicks(9999999)) 0 'Fraction just below one second'
Assert-RtcSeconds ($epoch.AddTicks(15000000)) 1 'Fraction must not round'
Assert-RtcSeconds ($wrap.AddTicks(-1)) ([uint32]::MaxValue) 'Last tick before wrap'
Assert-RtcSeconds ($wrap.AddTicks(9999999)) 0 'Last tick after wrap second'

# Treat input as local calendar fields; never shift them through UTC.
$fields = [datetime]::new(1970,1,1,12,34,56)
Assert-RtcSeconds ([datetime]::SpecifyKind($fields,[DateTimeKind]::Unspecified)) 2082890096 'Unspecified fields'
Assert-RtcSeconds ([datetime]::SpecifyKind($fields,[DateTimeKind]::Local)) 2082890096 'Local fields'
Assert-RtcSeconds ([datetime]::SpecifyKind($fields,[DateTimeKind]::Utc)) 2082890096 'UTC-labelled fields'

foreach ($date in @([datetime]::new(1903,12,31), $epoch.AddTicks(-1))) {
    $rejected = $false
    try { $null = ConvertTo-RtcSeconds -LocalDateTime $date }
    catch { $rejected = $true }
    if (-not $rejected) { throw "Pre-epoch input accepted: $($date.ToString('O'))" }
    $checks++
}

[ordered]@{ checks=$checks; result='RTC-TIME-PASS' } | ConvertTo-Json
