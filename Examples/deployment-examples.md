# Deployment Examples

This document provides practical examples for deploying the Windows Installer Cleanup Suite in various enterprise scenarios.

## Single Machine Cleanup

### Basic Cleanup
```powershell
# Test connectivity first
Test-Connection -ComputerName "PC001" -Count 1

# Preview what would be cleaned
.\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation List -FileType tmp

# Execute cleanup of temporary files
.\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation Clean -FileType tmp -OlderThanDays 30
```

### Conservative Cleanup
```powershell
# Conservative approach - only very old files
.\Core\Cleanup-RemoteWindowsInstaller.ps1 -ComputerName "PC001" -WhatIf

# Execute with interactive prompts
.\Core\Cleanup-RemoteWindowsInstaller.ps1 -ComputerName "PC001"
```

## Small Group Deployment (5-20 Machines)

### Manual List Processing
```powershell
# Define target computers
$computers = @(
    "PC001", "PC002", "PC003", "PC004", "PC005"
)

# Process each computer
foreach ($computer in $computers) {
    Write-Host "Processing $computer..." -ForegroundColor Green
    try {
        # Test connectivity
        if (Test-Connection -ComputerName $computer -Count 1 -Quiet) {
            # Execute cleanup
            .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Clean -FileType tmp -OlderThanDays 30
            Write-Host "✓ $computer completed successfully" -ForegroundColor Green
        } else {
            Write-Warning "✗ Cannot reach $computer"
        }
    }
    catch {
        Write-Error "✗ Error processing $computer`: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds 2
}
```

## Enterprise Deployment (100+ Machines)

### Batch Processing with Results Export
```powershell
# Import computer list from AD or CSV
$computers = Get-ADComputer -Filter "OperatingSystem -like '*Windows*'" | Select-Object -ExpandProperty Name
# OR from CSV file
# $computers = Import-Csv "computers.csv" | Select-Object -ExpandProperty ComputerName

$results = @()
$batchSize = 10
$processed = 0

Write-Host "Starting cleanup of $($computers.Count) computers..." -ForegroundColor Cyan

for ($i = 0; $i -lt $computers.Count; $i += $batchSize) {
    $batch = $computers[$i..([Math]::Min($i + $batchSize - 1, $computers.Count - 1))]
    
    # Process batch in parallel using jobs
    $jobs = @()
    foreach ($computer in $batch) {
        $jobs += Start-Job -ScriptBlock {
            param($comp, $scriptPath)
            try {
                if (Test-Connection -ComputerName $comp -Count 1 -Quiet) {
                    $result = & "$scriptPath\Core\Clean-RemoteInstallerHybrid.ps1" -ComputerName $comp -Operation Clean -FileType tmp -OlderThanDays 30 -ErrorAction Stop
                    return [PSCustomObject]@{
                        Computer = $comp
                        Status = "Success"
                        FilesDeleted = $result.FilesDeleted
                        SpaceFreedGB = $result.SpaceFreedGB
                        Timestamp = Get-Date
                        Details = "Cleanup completed successfully"
                    }
                } else {
                    return [PSCustomObject]@{
                        Computer = $comp
                        Status = "Unreachable"
                        FilesDeleted = 0
                        SpaceFreedGB = 0
                        Timestamp = Get-Date
                        Details = "Computer not reachable"
                    }
                }
            }
            catch {
                return [PSCustomObject]@{
                    Computer = $comp
                    Status = "Failed"
                    FilesDeleted = 0
                    SpaceFreedGB = 0
                    Timestamp = Get-Date
                    Details = $_.Exception.Message
                }
            }
        } -ArgumentList $computer, $PSScriptRoot
    }
    
    # Wait for batch completion
    $batchResults = $jobs | Wait-Job | Receive-Job
    $results += $batchResults
    $jobs | Remove-Job
    
    $processed += $batch.Count
    Write-Host "Processed $processed of $($computers.Count) computers..." -ForegroundColor Cyan
    
    # Brief pause between batches
    Start-Sleep -Seconds 5
}

# Export results
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$results | Export-Csv "cleanup-results-$timestamp.csv" -NoTypeInformation

# Summary report
$successful = $results | Where-Object {$_.Status -eq "Success"}
$failed = $results | Where-Object {$_.Status -eq "Failed"}
$unreachable = $results | Where-Object {$_.Status -eq "Unreachable"}

Write-Host "`n=== Deployment Summary ===" -ForegroundColor Green
Write-Host "Total Computers: $($results.Count)"
Write-Host "Successful: $($successful.Count) ($([math]::Round($successful.Count / $results.Count * 100, 1))%)"
Write-Host "Failed: $($failed.Count)"
Write-Host "Unreachable: $($unreachable.Count)"
Write-Host "Total Space Freed: $([math]::Round(($successful | Measure-Object SpaceFreedGB -Sum).Sum, 2)) GB"
Write-Host "Results exported to: cleanup-results-$timestamp.csv"
```

## Scheduled Maintenance Deployment

### Create Scheduled Task for Regular Cleanup
```powershell
# Script to be scheduled
$scheduledScript = @"
# Scheduled Windows Installer Cleanup
`$computers = Get-ADComputer -Filter "OperatingSystem -like '*Windows*'" | Select-Object -ExpandProperty Name
`$results = @()

foreach (`$computer in `$computers) {
    try {
        if (Test-Connection -ComputerName `$computer -Count 1 -Quiet) {
            `$result = & "C:\Scripts\Core\Clean-RemoteInstallerHybrid.ps1" -ComputerName `$computer -Operation Clean -FileType tmp -OlderThanDays 30
            `$results += [PSCustomObject]@{
                Computer = `$computer
                Status = "Success"
                SpaceFreedGB = `$result.SpaceFreedGB
                Timestamp = Get-Date
            }
        }
    }
    catch {
        `$results += [PSCustomObject]@{
            Computer = `$computer
            Status = "Failed"
            Error = `$_.Exception.Message
            Timestamp = Get-Date
        }
    }
}

`$results | Export-Csv "C:\Logs\scheduled-cleanup-`$(Get-Date -Format 'yyyyMMdd').csv" -NoTypeInformation
"@

# Save the scheduled script
$scheduledScript | Out-File -FilePath "C:\Scripts\Scheduled-Cleanup.ps1" -Encoding UTF8

# Create scheduled task
$action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-ExecutionPolicy Bypass -File C:\Scripts\Scheduled-Cleanup.ps1"
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At "02:00"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount

Register-ScheduledTask -TaskName "Windows Installer Cleanup" -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description "Weekly cleanup of Windows Installer cache files"
```

## Advanced Scenarios

### Aggressive Cleanup for Critical Space Issues
```powershell
# For machines with critical disk space issues
$criticalComputers = @("PC001", "PC002")  # Computers with <5% free space

foreach ($computer in $criticalComputers) {
    Write-Host "CRITICAL: Processing $computer with aggressive cleanup..." -ForegroundColor Red
    
    # Step 1: Conservative cleanup first
    .\Core\Cleanup-RemoteWindowsInstaller.ps1 -ComputerName $computer
    
    # Step 2: More aggressive if still needed
    .\Advanced\Cleanup-RemainingInstaller.ps1 -ComputerName $computer -AgeDays 7
    
    # Step 3: Full system cleanup if required
    .\Advanced\Remote-DiskSpaceCleanup.ps1 -ComputerName $computer
}
```

### Compliance and Audit Deployment
```powershell
# Deployment with comprehensive logging for compliance
$auditResults = @()

foreach ($computer in $computers) {
    $startTime = Get-Date
    
    try {
        # Pre-cleanup audit
        $preCleanup = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Size
        
        # Execute cleanup
        $cleanup = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Clean -FileType tmp -OlderThanDays 30
        
        # Post-cleanup audit
        $postCleanup = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Size
        
        $auditResults += [PSCustomObject]@{
            Computer = $computer
            StartTime = $startTime
            EndTime = Get-Date
            PreCleanupSizeGB = $preCleanup.TotalSizeGB
            PostCleanupSizeGB = $postCleanup.TotalSizeGB
            FilesDeleted = $cleanup.FilesDeleted
            SpaceFreedGB = $cleanup.SpaceFreedGB
            Status = "Completed"
            ExecutedBy = $env:USERNAME
            ScriptVersion = "1.0.0"
        }
    }
    catch {
        $auditResults += [PSCustomObject]@{
            Computer = $computer
            StartTime = $startTime
            EndTime = Get-Date
            Status = "Failed"
            Error = $_.Exception.Message
            ExecutedBy = $env:USERNAME
        }
    }
}

# Export audit results with timestamp
$auditResults | Export-Csv "audit-cleanup-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv" -NoTypeInformation
```

## Error Handling and Recovery

### Robust Deployment with Retry Logic
```powershell
function Invoke-CleanupWithRetry {
    param(
        [string]$ComputerName,
        [int]$MaxRetries = 3,
        [int]$RetryDelay = 30
    )
    
    for ($attempt = 1; $attempt -le $MaxRetries; $attempt++) {
        try {
            Write-Host "Attempt $attempt for $ComputerName..." -ForegroundColor Yellow
            
            if (-not (Test-Connection -ComputerName $ComputerName -Count 1 -Quiet)) {
                throw "Computer not reachable"
            }
            
            $result = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $ComputerName -Operation Clean -FileType tmp -OlderThanDays 30
            
            Write-Host "✓ $ComputerName completed successfully on attempt $attempt" -ForegroundColor Green
            return [PSCustomObject]@{
                Computer = $ComputerName
                Status = "Success"
                Attempt = $attempt
                Result = $result
            }
        }
        catch {
            Write-Warning "✗ Attempt $attempt failed for $ComputerName`: $($_.Exception.Message)"
            
            if ($attempt -eq $MaxRetries) {
                return [PSCustomObject]@{
                    Computer = $ComputerName
                    Status = "Failed"
                    Attempt = $attempt
                    Error = $_.Exception.Message
                }
            }
            
            Write-Host "Waiting $RetryDelay seconds before retry..." -ForegroundColor Yellow
            Start-Sleep -Seconds $RetryDelay
        }
    }
}

# Use the retry function
$computers = @("PC001", "PC002", "PC003")
$results = @()

foreach ($computer in $computers) {
    $results += Invoke-CleanupWithRetry -ComputerName $computer
}
```

## Performance Optimization Examples

### Optimized Large-Scale Deployment
```powershell
# Optimized for 1000+ machines
$computers = Get-Content "large-computer-list.txt"
$maxConcurrentJobs = 20
$results = @()

# Create job queue
$jobQueue = [System.Collections.Queue]::new($computers)
$runningJobs = @{}

while ($jobQueue.Count -gt 0 -or $runningJobs.Count -gt 0) {
    # Start new jobs up to the limit
    while ($runningJobs.Count -lt $maxConcurrentJobs -and $jobQueue.Count -gt 0) {
        $computer = $jobQueue.Dequeue()
        $job = Start-Job -ScriptBlock {
            param($comp, $scriptPath)
            & "$scriptPath\Core\Clean-RemoteInstallerHybrid.ps1" -ComputerName $comp -Operation Clean -FileType tmp -OlderThanDays 30
        } -ArgumentList $computer, $PSScriptRoot
        
        $runningJobs[$job.Id] = @{Job = $job; Computer = $computer}
    }
    
    # Check for completed jobs
    $completedJobs = $runningJobs.Values | Where-Object {$_.Job.State -eq "Completed"}
    foreach ($completedJob in $completedJobs) {
        $result = Receive-Job $completedJob.Job
        $results += [PSCustomObject]@{
            Computer = $completedJob.Computer
            Result = $result
            Timestamp = Get-Date
        }
        
        Remove-Job $completedJob.Job
        $runningJobs.Remove($completedJob.Job.Id)
    }
    
    # Brief pause to prevent CPU overload
    Start-Sleep -Milliseconds 100
}
```

These examples demonstrate various deployment scenarios from single machines to enterprise-scale operations, with appropriate error handling, logging, and performance considerations.
