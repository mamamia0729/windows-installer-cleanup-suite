# Summary Analysis
Write-Host "=== ANALYSIS SUMMARY ===" -ForegroundColor Cyan
 
# Analyze patterns
$ShutdownEvents = Get-WinEvent -FilterHashtable @{LogName='System'; ID=1074} -MaxEvents 20 -ErrorAction SilentlyContinue
 
if ($ShutdownEvents) {
     # Count by process
     $ProcessCounts = @{}
     $UserCounts = @{}
     $ReasonCounts = @{}
     
     foreach ($event in $ShutdownEvents) {
         $message = $event.Message
         
         # Extract process name
         if ($message -match "The process (.+?) \(") {
             $ProcessPath = $matches[1]
             $ProcessName = Split-Path $ProcessPath -Leaf
         } else {
             $ProcessName = "Unknown"
         }
         
         # Extract user
         if ($message -match "on behalf of user (.+?) for") {
             $User = $matches[1]
         } else {
             $User = "Unknown"
         }
         
         # Extract reason code
         if ($message -match "Reason Code: (.+?)[\r\n]") {
             $ReasonCode = $matches[1].Trim()
         } else {
             $ReasonCode = "Unknown"
         }
         
         # Count occurrences
         if ($ProcessCounts.ContainsKey($ProcessName)) {
             $ProcessCounts[$ProcessName]++
         } else {
             $ProcessCounts[$ProcessName] = 1
         }
         
         if ($UserCounts.ContainsKey($User)) {
             $UserCounts[$User]++
         } else {
             $UserCounts[$User] = 1
         }
         
         if ($ReasonCounts.ContainsKey($ReasonCode)) {
             $ReasonCounts[$ReasonCode]++
         } else {
             $ReasonCounts[$ReasonCode] = 1
         }
     }
     
     Write-Host ""
     Write-Host "TOP PROCESSES INITIATING SHUTDOWNS:" -ForegroundColor Yellow
     $ProcessCounts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
         Write-Host "  $($_.Key): $($_.Value) times" -ForegroundColor White
     }
     
     Write-Host ""
     Write-Host "TOP USERS INITIATING SHUTDOWNS:" -ForegroundColor Yellow
     $UserCounts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
         Write-Host "  $($_.Key): $($_.Value) times" -ForegroundColor White
     }
     
     Write-Host ""
     Write-Host "TOP SHUTDOWN REASON CODES:" -ForegroundColor Yellow
     $ReasonCounts.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
         $ReasonDescription = Get-ShutdownReasonDescription $_.Key
         Write-Host "  $($_.Key) ($ReasonDescription): $($_.Value) times" -ForegroundColor White
     }
     
     Write-Host ""
     Write-Host "POTENTIAL ISSUES DETECTED:" -ForegroundColor Red
     
     # Check for suspicious patterns
     if ($ProcessCounts.ContainsKey("RuntimeBroker.exe") -and $ProcessCounts["RuntimeBroker.exe"] -gt 1) {
         Write-Host "  ⚠️  RuntimeBroker.exe initiated $($ProcessCounts['RuntimeBroker.exe']) shutdowns (UNUSUAL - investigate for malware)" -ForegroundColor Red
     }
     
     if ($ReasonCounts.ContainsKey("0x800000ff") -and $ReasonCounts["0x800000ff"] -gt 2) {
         Write-Host "  ⚠️  $($ReasonCounts['0x800000ff']) shutdowns with 'No title for this reason' (automated/script-initiated)" -ForegroundColor Red
     }
     
     if ($ReasonCounts.ContainsKey("0x0") -and $ReasonCounts["0x0"] -gt 1) {
         Write-Host "  ⚠️  $($ReasonCounts['0x0']) unplanned shutdowns (potential system instability)" -ForegroundColor Red
     }
     
     if ($ProcessCounts.ContainsKey("TPython.exe")) {
         Write-Host "  ⚠️  TPython.exe initiated $($ProcessCounts['TPython.exe']) shutdowns (Tanium management software)" -ForegroundColor Yellow
     }
 }
 
 Write-Host ""
 Write-Host "=== SCRIPT COMPLETED ===" -ForegroundColor Cyan 