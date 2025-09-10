# Comprehensive reboot event detection
$RebootEvents = @{
     'System Restart Initiated' = Get-WinEvent -FilterHashtable @{LogName='System'; ID=1074} -MaxEvents 5 -ErrorAction SilentlyContinue
     'Event Log Started (Boot)' = Get-WinEvent -FilterHashtable @{LogName='System'; ID=6005} -MaxEvents 5 -ErrorAction SilentlyContinue
     'Event Log Stopped (Shutdown)' = Get-WinEvent -FilterHashtable @{LogName='System'; ID=6006} -MaxEvents 5 -ErrorAction SilentlyContinue
     'System Started' = Get-WinEvent -FilterHashtable @{LogName='System'; ID=6009} -MaxEvents 5 -ErrorAction SilentlyContinue
     'Unexpected Shutdown' = Get-WinEvent -FilterHashtable @{LogName='System'; ID=6008} -MaxEvents 5 -ErrorAction SilentlyContinue
 }
 
 foreach ($EventType in $RebootEvents.Keys) {
     Write-Host "`n=== $EventType ===" -ForegroundColor Yellow
     $RebootEvents[$EventType] | Format-Table TimeCreated, Id, LevelDisplayName -AutoSize
 } 