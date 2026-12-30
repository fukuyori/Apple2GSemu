# Convert local calendar fields without applying an offset or consulting the clock.
function ConvertTo-RtcSeconds {
    [CmdletBinding()]
    [OutputType([uint32])]
    param([Parameter(Mandatory)][datetime]$LocalDateTime)
    $wallTime = [DateTime]::SpecifyKind($LocalDateTime, [DateTimeKind]::Unspecified)
    $epoch = [DateTime]::new(1904, 1, 1, 0, 0, 0, [DateTimeKind]::Unspecified)
    if ($wallTime -lt $epoch) { throw 'RTC date must be on or after 1904-01-01.' }
    $wholeSeconds = [decimal]::Truncate([decimal]($wallTime - $epoch).Ticks / [TimeSpan]::TicksPerSecond)
    [uint32]($wholeSeconds % [decimal]4294967296)
}
