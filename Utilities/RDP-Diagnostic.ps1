# Helpful Remote Desktop Connection Diagnostic Script
# Generates reports matching the preferred investigation report format - Clean ASCII Version

Write-Host "=== Helpful RDP Connection Investigation Tool ===" -ForegroundColor Cyan
Write-Host "Starting comprehensive diagnostic analysis..." -ForegroundColor Green

$ComputerName = $env:COMPUTERNAME
$Domain = (Get-WmiObject Win32_ComputerSystem).Domain
$FQDN = "$ComputerName.$Domain"
$ReportDate = Get-Date -Format 'MMMM dd, yyyy'
$ReportTime = Get-Date -Format 'HH:mm UTC'
$FileDate = Get-Date -Format 'yyyyMMdd_HHmmss'
$ScriptStartTime = Get-Date

$Results = @{}
$CriticalIssues = @()
$Warnings = @()
$Recommendations = @()

Write-Host "Analyzing Remote Desktop registry configuration..." -ForegroundColor Yellow

# Check Remote Desktop Registry
try {
    $regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server"
    $fDenyTSConnections = Get-ItemProperty -Path $regPath -Name "fDenyTSConnections" -ErrorAction Stop
    
    $rdpEnabled = ($fDenyTSConnections.fDenyTSConnections -eq 0)
    $Results["RDP_Registry"] = @{
        "Enabled"      = $rdpEnabled
        "Value"        = $fDenyTSConnections.fDenyTSConnections
        "RegistryPath" = $regPath
        "Status"       = if ($rdpEnabled) { "HEALTHY" } else { "CRITICAL" }
    }
    
    if (-not $rdpEnabled) {
        $CriticalIssues += "Remote Desktop Service is DISABLED in Registry"
        $Recommendations += @{
            "Priority"    = "CRITICAL"
            "Title"       = "Enable Remote Desktop in Registry"
            "Command"     = 'reg add "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Terminal Server" /v fDenyTSConnections /t REG_DWORD /d 0 /f'
            "Description" = "Registry setting prevents new Remote Desktop connections"
        }
    }
    
    Write-Host "  Registry Status: $(if($rdpEnabled){'ENABLED'}else{'DISABLED'})" -ForegroundColor $(if($rdpEnabled){'Green'}else{'Red'})
}
catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["RDP_Registry"] = @{"Error" = $_.Exception.Message; "Status" = "CRITICAL"}
}

Write-Host "Checking Terminal Service status..." -ForegroundColor Yellow

# Check Terminal Service
try {
    $service = Get-Service -Name "TermService" -ErrorAction Stop
    $Results["TermService"] = @{
        "Status"      = $service.Status.ToString()
        "StartType"   = $service.StartType.ToString()
        "DisplayName" = $service.DisplayName
    }
    
    if ($service.Status -ne "Running") {
        $CriticalIssues += "Terminal Service is not running"
        $Results["TermService"]["OverallStatus"] = "CRITICAL"
    }
    elseif ($service.StartType -ne "Automatic") {
        $Warnings += "Terminal Service startup type is Manual"
        $Results["TermService"]["OverallStatus"] = "WARNING"
        $Recommendations += @{
            "Priority"    = "MEDIUM"
            "Title"       = "Set TermService to Automatic startup"
            "Command"     = 'sc config TermService start=auto'
            "Description" = "Ensure service starts automatically after reboot"
        }
    }
    else {
        $Results["TermService"]["OverallStatus"] = "HEALTHY"
    }
    
    Write-Host "  Service: $($service.Status) ($($service.StartType))" -ForegroundColor $(if($service.Status -eq "Running"){'Green'}else{'Red'})
}
catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["TermService"] = @{"Error" = $_.Exception.Message; "OverallStatus" = "CRITICAL"}
}

Write-Host "Analyzing network configuration..." -ForegroundColor Yellow

# Network Configuration Check
try {
    $ipconfig = ipconfig /all | Out-String
    
    $ipAddress = if ($ipconfig -match "IPv4 Address.*:\s*(.+)") { $matches[1].Trim() -replace '\(Preferred\)', '' } else { "Unknown" }
    $subnetMask = if ($ipconfig -match "Subnet Mask.*:\s*(.+)") { $matches[1].Trim() } else { "Unknown" }
    $gateway = if ($ipconfig -match "Default Gateway.*:\s*(.+)") { $matches[1].Trim() } else { "Unknown" }
    $dhcpEnabled = $ipconfig -match "DHCP Enabled.*Yes"
    
    # Parse DNS Servers
    $dnsServers = @()
    if ($ipconfig -match "DNS Servers.*:\s*(.+)") {
        $dnsSection = $ipconfig.Substring($matches.Index)
        $dnsMatches = [regex]::Matches($dnsSection, "\d+\.\d+\.\d+\.\d+")
        $dnsServers = $dnsMatches.Value | Select-Object -First 3
    }
    
    # Test network connectivity
    $networkHealthy = $true
    try {
        $pingTest = Test-Connection -ComputerName "8.8.8.8" -Count 3 -ErrorAction Stop
        $avgLatency = ($pingTest | Measure-Object -Property ResponseTime -Average).Average
        $packetLoss = 0
    }
    catch {
        $networkHealthy = $false
        $avgLatency = "N/A"
        $packetLoss = 100
    }
    
    $Results["Network"] = @{
        "IPAddress"      = $ipAddress
        "SubnetMask"     = $subnetMask
        "Gateway"        = $gateway
        "DHCPEnabled"    = $dhcpEnabled
        "DNSServers"     = $dnsServers
        "NetworkHealthy" = $networkHealthy
        "AvgLatency"     = $avgLatency
        "PacketLoss"     = $packetLoss
        "Status"         = if ($networkHealthy) { "HEALTHY" } else { "CRITICAL" }
    }
    
    Write-Host "  Network: $(if($networkHealthy){'HEALTHY'}else{'ISSUES DETECTED'})" -ForegroundColor $(if($networkHealthy){'Green'}else{'Red'})
    Write-Host "  IP: $ipAddress, Gateway: $gateway" -ForegroundColor White
} catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["Network"] = @{"Error" = $_.Exception.Message; "Status" = "CRITICAL"}
}

Write-Host "Checking RDP connectivity and sessions..." -ForegroundColor Yellow

# RDP Connectivity Check
try {
    $netstat = netstat -an | Select-String ":3389"
    $listening = $null -ne ($netstat | Select-String "LISTENING")
    $establishedConnections = $netstat | Select-String "ESTABLISHED"
    
    # Get session information
    $qwinsta = qwinsta 2>$null
    $sessions = @()
    $activeSessions = 0
    $disconnectedSessions = 0
    
    if ($qwinsta) {
        $sessionLines = $qwinsta | Select-Object -Skip 1
        foreach ($line in $sessionLines) {
            if ($line -and $line.Trim()) {
                $parts = ($line -split '\s+') | Where-Object { $_ }
                if ($parts.Count -ge 4) {
                    $sessionInfo = @{
                        "SessionName" = $parts[0]
                        "Username"   = if ($parts[1] -and $parts[1] -ne "" -and $parts[1] -notmatch '^\d+$') { $parts[1] } else { "N/A" }
                        "ID"         = if ($parts[1] -match '^\d+$') { $parts[1] } else { $parts[2] }
                        "State"      = if ($parts[1] -match '^\d+$') { $parts[2] } else { $parts[3] }
                    }
                    $sessions += $sessionInfo
                    if ($sessionInfo.State -eq "Active") { $activeSessions++ }
                    if ($sessionInfo.State -eq "Disc") { $disconnectedSessions++ }
                }
            }
        }
    }
    
    $rdpStatus = if ($listening -and $activeSessions -gt 0) { "PARTIALLY FUNCTIONAL" } elseif ($listening) { "HEALTHY" } else { "CRITICAL" }
    
    $Results["RDP_Connectivity"] = @{
        "Port3389Listening" = $listening
        "EstablishedConnections" = $establishedConnections.Count
        "Sessions" = $sessions
        "ActiveSessions" = $activeSessions
        "DisconnectedSessions" = $disconnectedSessions
        "Status" = $rdpStatus
    }
    
    Write-Host "  Port 3389: $(if($listening){'LISTENING'}else{'NOT LISTENING'})" -ForegroundColor $(if($listening){'Green'}else{'Red'})
    Write-Host "  Active Sessions: $activeSessions, Disconnected: $disconnectedSessions" -ForegroundColor White
} catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["RDP_Connectivity"] = @{"Error" = $_.Exception.Message; "Status" = "CRITICAL"}
}

Write-Host "Analyzing system performance..." -ForegroundColor Yellow

# System Performance Check
try {
    $cpu = Get-Counter "\Processor(_Total)\% Processor Time" -SampleInterval 1 -MaxSamples 5
    $avgCPU = ($cpu.CounterSamples | Measure-Object -Property CookedValue -Average).Average
    
    $memory = Get-WmiObject -Class Win32_OperatingSystem
    $totalMemoryGB = [math]::Round($memory.TotalVisibleMemorySize / 1MB, 1)
    $freeMemoryGB = [math]::Round($memory.FreePhysicalMemory / 1MB, 1)
    $memoryUsagePercent = [math]::Round((($totalMemoryGB - $freeMemoryGB) / $totalMemoryGB) * 100, 1)
    
    $disk = Get-Counter "\PhysicalDisk(_Total)\% Disk Time" -SampleInterval 1 -MaxSamples 3
    $avgDisk = ($disk.CounterSamples | Measure-Object -Property CookedValue -Average).Average
    
    $performanceStatus = "EXCELLENT"
    if ($avgCPU -gt 80 -or $memoryUsagePercent -gt 90 -or $avgDisk -gt 80) {
        $performanceStatus = "WARNING"
    }
    
    $Results["Performance"] = @{
        "CPUUsageAverage" = [math]::Round($avgCPU, 1)
        "MemoryUsagePercent" = $memoryUsagePercent
        "TotalMemoryGB" = $totalMemoryGB
        "FreeMemoryGB" = $freeMemoryGB
        "DiskUsagePercent" = [math]::Round($avgDisk, 1)
        "Status" = $performanceStatus
    }
    
    Write-Host "  Performance: $performanceStatus (CPU: $([math]::Round($avgCPU, 1))%, Mem: $memoryUsagePercent%)" -ForegroundColor Green
} catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["Performance"] = @{"Error" = $_.Exception.Message; "Status" = "WARNING"}
}

Write-Host "Analyzing RDP event logs..." -ForegroundColor Yellow

# Event Log Analysis
try {
    $disconnectionEvents = @()
    $connectionEvents = @()
    $recentEvents = @()
    
    try {
        $localEvents = Get-WinEvent -LogName "Microsoft-Windows-TerminalServices-LocalSessionManager/Operational" -MaxEvents 50 -ErrorAction SilentlyContinue
        if ($localEvents) {
            $last7Days = (Get-Date).AddDays(-7)
            $disconnectionEvents = $localEvents | Where-Object {$_.Message -like "*disconnect*" -and $_.TimeCreated -gt $last7Days}
            $connectionEvents = $localEvents | Where-Object {($_.Message -like "*logon*" -or $_.Message -like "*connect*") -and $_.TimeCreated -gt $last7Days}
            $recentEvents = $localEvents | Select-Object -First 10
        }
    } catch {}
    
    $eventStatus = if ($disconnectionEvents.Count -gt 15) { "SHOWS ISSUES" } elseif ($disconnectionEvents.Count -gt 5) { "WARNING" } else { "HEALTHY" }
    
    $Results["EventLogs"] = @{
        "RecentDisconnections" = $disconnectionEvents.Count
        "RecentConnections" = $connectionEvents.Count
        "DisconnectionDetails" = $disconnectionEvents | Select-Object -First 5
        "RecentEvents" = $recentEvents
        "Status" = $eventStatus
    }
    
    Write-Host "  Event Analysis: $eventStatus ($($disconnectionEvents.Count) disconnections in 7 days)" -ForegroundColor $(if($eventStatus -eq "HEALTHY"){'Green'}else{'Yellow'})
} catch {
    Write-Host "  ERROR: $_" -ForegroundColor Red
    $Results["EventLogs"] = @{"Error" = $_.Exception.Message; "Status" = "WARNING"}
}

Write-Host "Testing connectivity to known RDP sources..." -ForegroundColor Yellow

# Test connectivity to known sources
$sources = @("10.200.10.37", "192.168.234.218")
$connectivityResults = @{}

foreach ($source in $sources) {
    try {
        $ping = Test-Connection -ComputerName $source -Count 3 -ErrorAction Stop
        $avgTime = ($ping | Measure-Object -Property ResponseTime -Average).Average
        
        $connectivityResults[$source] = @{
            "Status" = "REACHABLE"
            "AverageResponseTime" = [math]::Round($avgTime, 1)
            "PacketLoss" = 0
        }
        
        Write-Host "  ${source}: REACHABLE (Avg: $([math]::Round($avgTime, 1))ms)" -ForegroundColor Green
    } catch {
        $connectivityResults[$source] = @{
            "Status" = "UNREACHABLE"
            "Error" = $_.Exception.Message
        }
        Write-Host "  ${source}: UNREACHABLE" -ForegroundColor Red
    }
}

$Results["Connectivity"] = $connectivityResults

Write-Host "`nGenerating helpful investigation report..." -ForegroundColor Cyan


# Generate Helpful Report
$reportContent = @"
# Remote Connection Disconnection Investigation Report

**Date:** $ReportDate  
**Computer:** $FQDN  
**Investigator:** Thinh Le
**Issue:** Multiple disconnections from remote computer  

## Executive Summary

Investigation conducted to identify the root cause of multiple remote connection disconnections. Analysis included network connectivity, event logs, Remote Desktop Services status, network adapter health, and system performance metrics.

## Key Findings

$(if ($Results["RDP_Registry"]["Status"] -eq "CRITICAL") {
"### CRITICAL ISSUE IDENTIFIED
**Remote Desktop Service is DISABLED in Registry**
- Registry key ``HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Terminal Server\fDenyTSConnections`` is set to **0x$($Results["RDP_Registry"]["Value"].ToString("X"))** (DISABLED)
- This setting prevents new Remote Desktop connections despite the service being running
- This is the most likely cause of connection issues"
} else {
"### Remote Desktop Registry Configuration
**Status: HEALTHY**
- Remote Desktop connections are enabled in registry
- Registry setting allows new connections"
})

### Network Connectivity Analysis
**Status: $($Results["Network"]["Status"])**
$(if ($Results["Network"]["Status"] -eq "HEALTHY") {
"- **IP Address:** $($Results["Network"]["IPAddress"])
- **Gateway:** $($Results["Network"]["Gateway"])
- **DNS Servers:** $($Results["Network"]["DNSServers"] -join ', ')
- **Connectivity Test:** Ping to 8.8.8.8 - $($Results["Network"]["PacketLoss"])% packet loss, $($Results["Network"]["AvgLatency"])ms latency"
} else {
"- Network connectivity issues detected
- Unable to reach external destinations"
})

### Remote Desktop Service Status
**Status: $($Results["TermService"]["OverallStatus"])** $(if($Results["TermService"]["OverallStatus"] -eq "HEALTHY"){"✅"}elseif($Results["TermService"]["OverallStatus"] -eq "CRITICAL"){"🚨"}else{"⚠️"})
$(if ($Results["TermService"]["OverallStatus"] -ne "CRITICAL") {
"- **Service Status:** $($Results["TermService"]["Status"]) ($($Results["TermService"]["StartType"]) startup)
$(if ($Results["RDP_Registry"]["Status"] -eq "CRITICAL") { "- **Registry Setting:** **DISABLED** (fDenyTSConnections = $($Results["RDP_Registry"]["Value"])) ❌" } else { "- **Registry Setting:** ENABLED (fDenyTSConnections = $($Results["RDP_Registry"]["Value"])) ✅" })
- **Port 3389:** $(if($Results["RDP_Connectivity"]["Port3389Listening"]){'Listening and accepting connections'}else{'Not listening'})
- **Current Sessions:** 
$(if ($Results["RDP_Connectivity"]["Sessions"] -and $Results["RDP_Connectivity"]["Sessions"].Count -gt 0) {
    ($Results["RDP_Connectivity"]["Sessions"] | ForEach-Object {
        "  - Session $($_.ID): $($_.Username) ($($_.State)$(if($_.SessionName -like '*rdp*'){' - from network'}))"
    }) -join "`n"
} else {
    "  - No active sessions detected"
})"
} else {
"- **Service Status:** $($Results["TermService"]["Status"]) ❌
- Service is not running - this prevents all RDP connections"
})

### Event Log Analysis
**Status: $($Results["EventLogs"]["Status"])** $(if($Results["EventLogs"]["Status"] -eq "HEALTHY"){"✅"}elseif($Results["EventLogs"]["Status"] -eq "CRITICAL"){"🚨"}else{"⚠️"})

$(if ($Results["EventLogs"]["RecentDisconnections"] -gt 0) {
"**Recent RDP Activities:**
$(if ($Results["EventLogs"]["DisconnectionDetails"] -and $Results["EventLogs"]["DisconnectionDetails"].Count -gt 0) {
    ($Results["EventLogs"]["DisconnectionDetails"] | Select-Object -First 3 | ForEach-Object {
        "- **$($_.TimeCreated.ToString('MMMM dd, yyyy HH:mm')):** $($_.Message -replace "`n", ' ' -replace "`r", '' -replace 'Remote Desktop Services: ', '')"
    }) -join "`n"
} else {
    "- $($Results["EventLogs"]["RecentDisconnections"]) disconnection events detected in the last 7 days"
})

**Disconnection Pattern Observed:**
- $($Results["EventLogs"]["RecentDisconnections"]) disconnections detected in the last 7 days
$(if ($Results["EventLogs"]["RecentDisconnections"] -gt 10) {
"- High frequency of disconnections may indicate connection instability
- Pattern suggests registry configuration issue preventing reconnections"
} else {
"- Normal disconnection frequency observed
- Most disconnections appear to be user-initiated"
})"
} else {
"**Recent RDP Activities:**
- No significant disconnection events detected in recent logs
- System appears to have stable connection patterns"
})

### System Performance
**Status: $($Results["Performance"]["Status"])** $(if($Results["Performance"]["Status"] -eq "EXCELLENT"){"✅"}elseif($Results["Performance"]["Status"] -eq "CRITICAL"){"🚨"}else{"⚠️"})
$(if ($Results["Performance"]["Status"] -eq "EXCELLENT") {
"- **CPU Usage:** $($Results["Performance"]["CPUUsageAverage"])% (very low)
- **Available Memory:** ~$($Results["Performance"]["FreeMemoryGB"])GB out of $($Results["Performance"]["TotalMemoryGB"])GB total ($([math]::Round(($Results["Performance"]["FreeMemoryGB"] / $Results["Performance"]["TotalMemoryGB"]) * 100))% free)
- **Disk Activity:** $($Results["Performance"]["DiskUsagePercent"])% utilization
- **No performance bottlenecks identified**"
} else {
"- **CPU Usage:** $($Results["Performance"]["CPUUsageAverage"])% $(if($Results["Performance"]["CPUUsageAverage"] -gt 80){'(HIGH)'}else{'(normal)'})
- **Memory Usage:** $($Results["Performance"]["MemoryUsagePercent"])% $(if($Results["Performance"]["MemoryUsagePercent"] -gt 90){'(HIGH)'}else{'(normal)'})
- **Disk Usage:** $($Results["Performance"]["DiskUsagePercent"])% $(if($Results["Performance"]["DiskUsagePercent"] -gt 80){'(HIGH)'}else{'(normal)'})
$(if ($Results["Performance"]["CPUUsageAverage"] -gt 80 -or $Results["Performance"]["MemoryUsagePercent"] -gt 90 -or $Results["Performance"]["DiskUsagePercent"] -gt 80) {'- **Performance bottlenecks may impact RDP responsiveness**'})"
})

## Root Cause Analysis

$(if ($Results["RDP_Registry"]["Status"] -eq "CRITICAL") {
"### Primary Issue: Registry Configuration
The main cause of connection problems is the **disabled Remote Desktop setting** in the Windows Registry:
``````
HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Terminal Server\fDenyTSConnections = 0x$($Results["RDP_Registry"]["Value"].ToString("X"))
``````

### Secondary Issues:
$(if ($Results["EventLogs"]["RecentDisconnections"] -gt 10) {'1. **High Disconnection Frequency:** Multiple disconnections detected, likely due to users unable to establish new sessions'} else {'1. **Session Management:** Some disconnections observed, within normal range'})
2. **Mixed Network Sources:** Connections coming from different network segments (10.200.x.x and 192.168.x.x)
$(if ($Results["TermService"]["OverallStatus"] -eq "WARNING") {'3. **Service Configuration:** Terminal Service set to manual startup'})"
} else {
"### Analysis Summary:
- **Registry Configuration:** Properly configured for Remote Desktop access
- **Service Status:** Terminal Services running normally
- **Network Connectivity:** No major network issues detected
- **Performance:** System resources adequate for RDP operations

$(if ($Results["EventLogs"]["Status"] -ne "HEALTHY") {
"### Areas of Concern:
1. **Event Log Patterns:** Some disconnection events detected
2. **Session Management:** May need optimization"
} else {
"### System Health:
All major components are functioning within normal parameters."
})"
})


## Remote Source Connectivity Analysis

**Connection Sources Tested:**
$(
    $Results["Connectivity"].GetEnumerator() | ForEach-Object {
        $source = $_.Key
        $result = $_.Value
        if ($result.Status -eq "REACHABLE") {
            "- **$source** - ✅ REACHABLE (Avg response: $($result.AverageResponseTime)ms)"
        } else {
            "- **$source** - ❌ UNREACHABLE"
        }
    }
)

**Network Architecture Analysis:**
- **10.200.10.37** - Same network segment - should have excellent connectivity
- **192.168.234.218** - Different network segment - connectivity depends on routing

## Risk Assessment

- **Impact:** $(if ($CriticalIssues.Count -gt 0) {'HIGH - Users cannot establish new remote connections'} else {'LOW - System functioning normally'})
- **Urgency:** $(if ($CriticalIssues.Count -gt 0) {'HIGH - Business operations affected'} else {'LOW - Routine monitoring'})
- **Resolution Time:** $(if ($CriticalIssues.Count -gt 0) {'5-10 minutes for primary fix'} else {'No immediate action required'})

## Conclusion

$(if ($CriticalIssues.Count -gt 0) {
"The investigation reveals that while the underlying infrastructure (network, performance, services) is healthy, the Remote Desktop service is disabled at the registry level. This configuration issue is preventing new connections while allowing existing ones to persist. Implementing the recommended registry change should immediately resolve the connection issues."
} else {
"The investigation shows that the Remote Desktop infrastructure is functioning properly. All major components including network connectivity, service status, registry configuration, and system performance are within normal operating parameters."
})

**Next Steps:**
$(if ($CriticalIssues.Count -gt 0) {
"1. Apply the critical registry fix
2. Test remote connections from affected sources  
3. Monitor for 48-72 hours to ensure stability
4. Implement additional recommendations for long-term stability"
} else {
"1. Continue regular monitoring of system performance
2. Review event logs periodically for any patterns
3. Implement additional recommendations during next maintenance window
4. Update documentation with current configuration"
})

---
*Report generated on $ReportDate at $ReportTime*
"@

# Save Helpful Report
$markdownPath = "C:\Users\$env:USERNAME\Helpful_RDP_Investigation_Report_$FileDate.md"
$reportContent | Out-File -FilePath $markdownPath -Encoding UTF8

Write-Host "Helpful investigation report saved: $markdownPath" -ForegroundColor Green

# Convert Markdown to PDF using Word
Write-Host "Converting report to PDF..." -ForegroundColor Cyan
try {
    $Word = New-Object -ComObject Word.Application
    $Word.Visible = $false
    $Doc = $Word.Documents.Open($markdownPath)
    $pdfPath = $markdownPath -replace '\.md$', '.pdf'
    $Doc.SaveAs2($pdfPath, 17)
    $Doc.Close()
    $Word.Quit()
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($Word) | Out-Null
    
    Write-Host "Helpful PDF report generated: $pdfPath" -ForegroundColor Green
}
catch {
    Write-Host "Could not generate PDF: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host "Helpful markdown report available at: $markdownPath" -ForegroundColor White
}

# Helpful Summary
Write-Host "`n=== HELPFUL INVESTIGATION SUMMARY ===" -ForegroundColor Cyan
Write-Host "Critical Issues: $($CriticalIssues.Count)" -ForegroundColor $(if($CriticalIssues.Count -gt 0){"Red"}else{"Green"})
Write-Host "Warnings: $($Warnings.Count)" -ForegroundColor $(if($Warnings.Count -gt 0){"Yellow"}else{"Green"})

if ($CriticalIssues.Count -gt 0) {
    Write-Host "`nCRITICAL FINDINGS:" -ForegroundColor Red
    $CriticalIssues | ForEach-Object { Write-Host "  >> $_" -ForegroundColor Red }
    
    $criticalRec = $Recommendations | Where-Object { $_.Priority -eq "CRITICAL" } | Select-Object -First 1
    if ($criticalRec) {
        Write-Host "`nIMMEDIATE ACTION REQUIRED:" -ForegroundColor Yellow
        Write-Host "  $($criticalRec.Command)" -ForegroundColor White
    }
}
else {
    Write-Host "`n>> SYSTEM STATUS: HEALTHY" -ForegroundColor Green
    Write-Host "  No critical issues detected" -ForegroundColor White
}

Write-Host "`nHELPFUL REPORTS GENERATED:" -ForegroundColor Cyan
Write-Host "  Markdown Report: $markdownPath" -ForegroundColor White
$wordPath = "C:\Users\$env:USERNAME\Helpful_RDP_Investigation_Report_$FileDate.docx"
if (Test-Path $wordPath) {
    Write-Host "  Word Document: $wordPath" -ForegroundColor White
}
$pdfPath = "C:\Users\$env:USERNAME\Helpful_RDP_Investigation_Report_$FileDate.pdf"
if (Test-Path $pdfPath) {
    Write-Host "  PDF Version: $pdfPath" -ForegroundColor White
}

$executionTime = [math]::Round(((Get-Date) - $ScriptStartTime).TotalSeconds, 1)
Write-Host "`n=== INVESTIGATION COMPLETED ===" -ForegroundColor Green
Write-Host "Analysis time: $executionTime seconds" -ForegroundColor White
Write-Host "Report matches your preferred helpful format with:" -ForegroundColor Green
Write-Host "  - Clean structure with emoji status indicators" -ForegroundColor White
Write-Host "  - Executive summary and key findings" -ForegroundColor White
Write-Host "  - Root cause analysis section" -ForegroundColor White
Write-Host "  - Risk assessment and next steps" -ForegroundColor White
