#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Remote Disk Space Cleanup and Troubleshooting Tool
    
.DESCRIPTION
    This script diagnoses and resolves disk space issues on remote Windows computers,
    particularly focusing on Windows Installer cache bloat and Windows Update cleanup.
    
.PARAMETER ComputerName
    The name or IP address of the remote computer to troubleshoot
    
.PARAMETER SkipVerification
    Skip the initial computer connectivity verification
    
.PARAMETER DryRun
    Perform analysis only without making any changes
    
.EXAMPLE
    .\Remote-DiskSpaceCleanup.ps1
    # Interactive mode - prompts for computer name
    
.EXAMPLE
    .\Remote-DiskSpaceCleanup.ps1 -ComputerName "LJA-MXL4424Z7V"
    # Direct computer specification
    
.EXAMPLE
    .\Remote-DiskSpaceCleanup.ps1 -ComputerName "192.168.1.100" -DryRun
    # Analysis only, no cleanup
    
.NOTES
    Author: IT Support Team
    Version: 1.0
    Created: 2025-08-26
    
    Requirements:
    - PowerShell 5.1 or higher
    - Administrative privileges
    - Network access to target computer
    - WMI/RPC access to target computer
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$ComputerName,
    
    [Parameter(Mandatory=$false)]
    [switch]$SkipVerification,
    
    [Parameter(Mandatory=$false)]
    [switch]$DryRun
)

# Script configuration
$Script:MinimumFreeSpacePercent = 15
$Script:CriticalFreeSpacePercent = 5
$Script:OldFileAgeDays = 120
$Script:VeryOldFileAgeDays = 180

# Color coding for output
function Write-ColorOutput {
    param(
        [string]$Message,
        [string]$Color = "White"
    )
    
    $colors = @{
        "Red" = "Red"
        "Green" = "Green" 
        "Yellow" = "Yellow"
        "Blue" = "Blue"
        "Cyan" = "Cyan"
        "White" = "White"
    }
    
    if ($colors.ContainsKey($Color)) {
        Write-Host $Message -ForegroundColor $colors[$Color]
    } else {
        Write-Host $Message
    }
}

function Write-Header {
    param([string]$Title)
    Write-ColorOutput "=" * 60 -Color "Cyan"
    Write-ColorOutput " $Title" -Color "Cyan"
    Write-ColorOutput "=" * 60 -Color "Cyan"
}

function Write-Progress {
    param([string]$Message)
    Write-ColorOutput "[INFO] $Message" -Color "Blue"
}

function Write-Success {
    param([string]$Message)
    Write-ColorOutput "[SUCCESS] $Message" -Color "Green"
}

function Write-Warning {
    param([string]$Message)
    Write-ColorOutput "[WARNING] $Message" -Color "Yellow"
}

function Write-Error {
    param([string]$Message)
    Write-ColorOutput "[ERROR] $Message" -Color "Red"
}

function Get-ComputerNameInput {
    if ([string]::IsNullOrWhiteSpace($ComputerName)) {
        Write-Header "Remote Disk Space Cleanup Tool"
        Write-Host ""
        Write-ColorOutput "This tool will diagnose and clean disk space issues on remote computers." -Color "White"
        Write-ColorOutput "It specializes in fixing Windows Installer cache bloat and update cleanup." -Color "White"
        Write-Host ""
        
        do {
            $ComputerName = Read-Host "Enter the computer name or IP address"
            if ([string]::IsNullOrWhiteSpace($ComputerName)) {
                Write-Warning "Computer name cannot be empty. Please try again."
            }
        } while ([string]::IsNullOrWhiteSpace($ComputerName))
    }
    
    return $ComputerName.Trim()
}

function Test-ComputerConnectivity {
    param([string]$Computer)
    
    Write-Progress "Testing connectivity to $Computer..."
    
    # Test basic ping
    Write-Progress "Testing ping connectivity..."
    $pingResult = Test-NetConnection -ComputerName $Computer -InformationLevel Quiet
    if (-not $pingResult) {
        Write-Error "Computer $Computer is not reachable via ping"
        return $false
    }
    Write-Success "Ping successful"
    
    # Test WMI/RPC connectivity (port 135)
    Write-Progress "Testing WMI/RPC connectivity (port 135)..."
    $rpcTest = Test-NetConnection -ComputerName $Computer -Port 135 -InformationLevel Quiet
    if (-not $rpcTest) {
        Write-Error "Cannot connect to WMI/RPC on $Computer (port 135 blocked)"
        return $false
    }
    Write-Success "WMI/RPC connectivity confirmed"
    
    # Test administrative share access
    Write-Progress "Testing administrative share access..."
    $adminShare = "\\$Computer\C$"
    if (-not (Test-Path $adminShare)) {
        Write-Error "Cannot access administrative share $adminShare"
        Write-Warning "This may be due to:"
        Write-Warning "- Insufficient permissions"
        Write-Warning "- Windows Firewall blocking file sharing"
        Write-Warning "- Administrative shares disabled"
        return $false
    }
    Write-Success "Administrative share access confirmed"
    
    # Test WMI query capability
    Write-Progress "Testing WMI query capability..."
    try {
        $wmiTest = Get-WmiObject -Class Win32_LogicalDisk -ComputerName $Computer -ErrorAction Stop
        Write-Success "WMI query capability confirmed"
        return $true
    } catch {
        Write-Error "WMI query failed: $($_.Exception.Message)"
        return $false
    }
}

function Get-DiskSpaceInfo {
    param([string]$Computer)
    
    Write-Progress "Retrieving disk space information..."
    
    try {
        $disks = Get-WmiObject -Class Win32_LogicalDisk -ComputerName $Computer | Where-Object {$_.DriveType -eq 3}
        
        $diskInfo = @()
        foreach ($disk in $disks) {
            $info = [PSCustomObject]@{
                Drive = $disk.DeviceID
                TotalSizeGB = [math]::Round($disk.Size/1GB, 2)
                FreeSpaceGB = [math]::Round($disk.FreeSpace/1GB, 2)
                PercentFree = [math]::Round(($disk.FreeSpace/$disk.Size)*100, 2)
                Status = ""
            }
            
            # Determine status
            if ($info.PercentFree -lt $Script:CriticalFreeSpacePercent) {
                $info.Status = "CRITICAL"
            } elseif ($info.PercentFree -lt $Script:MinimumFreeSpacePercent) {
                $info.Status = "LOW"
            } else {
                $info.Status = "OK"
            }
            
            $diskInfo += $info
        }
        
        return $diskInfo
    } catch {
        Write-Error "Failed to retrieve disk information: $($_.Exception.Message)"
        return $null
    }
}

function Get-DirectorySizes {
    param(
        [string]$Computer,
        [string]$Drive = "C:"
    )
    
    Write-Progress "Analyzing directory sizes on $Drive..."
    
    $directories = @("Windows", "Users", "Program Files", "Program Files (x86)", "ProgramData", "temp")
    $results = @()
    
    foreach ($dir in $directories) {
        $path = "\\$Computer\$Drive\$dir"
        if (Test-Path $path) {
            Write-Progress "Analyzing $dir..."
            try {
                $result = robocopy $path "NULL" /L /XJ /R:0 /W:0 /NP /NDL /NC /BYTES /S 2>$null | Select-String "Bytes :"
                if ($result) {
                    $bytes = [regex]::Match($result, "(\d+)").Value
                    if ($bytes) {
                        $sizeGB = [math]::Round([long]$bytes / 1GB, 2)
                        $results += [PSCustomObject]@{
                            Directory = $dir
                            SizeGB = $sizeGB
                            Path = $path
                        }
                    }
                }
            } catch {
                Write-Warning "Could not analyze $dir`: $($_.Exception.Message)"
            }
        }
    }
    
    return $results | Sort-Object SizeGB -Descending
}

function Get-WindowsInstallerAnalysis {
    param([string]$Computer)
    
    Write-Progress "Analyzing Windows Installer directory..."
    
    $installerPath = "\\$Computer\C$\Windows\Installer"
    
    if (-not (Test-Path $installerPath)) {
        Write-Warning "Windows Installer directory not found"
        return $null
    }
    
    try {
        # Get overall size
        $result = robocopy $installerPath "NULL" /L /XJ /R:0 /W:0 /NP /NDL /NC /BYTES /S 2>$null | Select-String "Bytes :"
        $totalSizeGB = 0
        if ($result) {
            $bytes = [regex]::Match($result, "(\d+)").Value
            if ($bytes) {
                $totalSizeGB = [math]::Round([long]$bytes / 1GB, 2)
            }
        }
        
        # Analyze file types
        $files = Get-ChildItem $installerPath -File -ErrorAction SilentlyContinue
        $msiFiles = $files | Where-Object {$_.Extension -eq ".msi"}
        $mspFiles = $files | Where-Object {$_.Extension -eq ".msp"}
        
        # Find old files
        $oldDate = (Get-Date).AddDays(-$Script:OldFileAgeDays)
        $veryOldDate = (Get-Date).AddDays(-$Script:VeryOldFileAgeDays)
        
        $oldMspFiles = $mspFiles | Where-Object {$_.LastWriteTime -lt $oldDate}
        $veryOldMspFiles = $mspFiles | Where-Object {$_.LastWriteTime -lt $veryOldDate}
        
        return [PSCustomObject]@{
            TotalSizeGB = $totalSizeGB
            TotalFiles = $files.Count
            MSIFiles = $msiFiles.Count
            MSPFiles = $mspFiles.Count
            OldMSPFiles = $oldMspFiles.Count
            VeryOldMSPFiles = $veryOldMspFiles.Count
            OldMSPSizeGB = if ($oldMspFiles) { [math]::Round(($oldMspFiles | Measure-Object Length -Sum).Sum/1GB, 2) } else { 0 }
            VeryOldMSPSizeGB = if ($veryOldMspFiles) { [math]::Round(($veryOldMspFiles | Measure-Object Length -Sum).Sum/1GB, 2) } else { 0 }
            Path = $installerPath
        }
    } catch {
        Write-Error "Failed to analyze Windows Installer directory: $($_.Exception.Message)"
        return $null
    }
}

function Start-RemoteCleanupProcess {
    param(
        [string]$Computer,
        [string]$ProcessName,
        [string]$Arguments,
        [string]$Description
    )
    
    if ($DryRun) {
        Write-Warning "[DRY RUN] Would execute: $ProcessName $Arguments"
        return $null
    }
    
    Write-Progress "Starting $Description..."
    
    try {
        $result = Invoke-WmiMethod -Class Win32_Process -Name Create -ArgumentList "$ProcessName $Arguments" -ComputerName $Computer
        if ($result.ReturnValue -eq 0) {
            Write-Success "$Description started successfully (Process ID: $($result.ProcessId))"
            return $result.ProcessId
        } else {
            Write-Error "Failed to start $Description. Return code: $($result.ReturnValue)"
            return $null
        }
    } catch {
        Write-Error "Error starting $Description`: $($_.Exception.Message)"
        return $null
    }
}

function Remove-OldMSPFiles {
    param(
        [string]$Computer,
        [int]$AgeDays = $Script:OldFileAgeDays,
        [int]$MaxFilesToDelete = 200
    )
    
    $installerPath = "\\$Computer\C$\Windows\Installer"
    
    Write-Progress "Removing MSP files older than $AgeDays days..."
    
    if ($DryRun) {
        $oldDate = (Get-Date).AddDays(-$AgeDays)
        $oldMspFiles = Get-ChildItem $installerPath -Filter "*.msp" | Where-Object {$_.LastWriteTime -lt $oldDate} | Sort-Object Length -Descending
        
        if ($oldMspFiles.Count -gt 0) {
            $totalSize = ($oldMspFiles | Measure-Object Length -Sum).Sum
            Write-Warning "[DRY RUN] Would delete $($oldMspFiles.Count) MSP files totaling $([math]::Round($totalSize/1GB, 2)) GB"
            return @{
                FilesFound = $oldMspFiles.Count
                TotalSizeGB = [math]::Round($totalSize/1GB, 2)
                FilesDeleted = 0
                SizeDeletedGB = 0
            }
        } else {
            Write-Progress "No MSP files older than $AgeDays days found"
            return @{
                FilesFound = 0
                TotalSizeGB = 0
                FilesDeleted = 0
                SizeDeletedGB = 0
            }
        }
    }
    
    try {
        $oldDate = (Get-Date).AddDays(-$AgeDays)
        $oldMspFiles = Get-ChildItem $installerPath -Filter "*.msp" | Where-Object {$_.LastWriteTime -lt $oldDate} | Sort-Object Length -Descending
        
        if ($oldMspFiles.Count -eq 0) {
            Write-Progress "No MSP files older than $AgeDays days found"
            return @{
                FilesFound = 0
                TotalSizeGB = 0
                FilesDeleted = 0
                SizeDeletedGB = 0
            }
        }
        
        # Limit the number of files to delete for safety
        if ($oldMspFiles.Count -gt $MaxFilesToDelete) {
            Write-Warning "Found $($oldMspFiles.Count) old files, limiting deletion to $MaxFilesToDelete for safety"
            $oldMspFiles = $oldMspFiles | Select-Object -First $MaxFilesToDelete
        }
        
        $totalSizeToDelete = ($oldMspFiles | Measure-Object Length -Sum).Sum
        Write-Progress "Found $($oldMspFiles.Count) MSP files to delete totaling $([math]::Round($totalSizeToDelete/1GB, 2)) GB"
        
        $deletedCount = 0
        $deletedSize = 0
        $batchSize = 10
        
        for ($i = 0; $i -lt $oldMspFiles.Count; $i += $batchSize) {
            $batch = $oldMspFiles[$i..([Math]::Min($i + $batchSize - 1, $oldMspFiles.Count - 1))]
            
            foreach ($file in $batch) {
                try {
                    Remove-Item $file.FullName -Force -ErrorAction Stop
                    $deletedSize += $file.Length
                    $deletedCount++
                    
                    if ($deletedCount % 25 -eq 0) {
                        Write-Progress "Deleted $deletedCount files, freed $([math]::Round($deletedSize/1GB, 2)) GB"
                    }
                } catch {
                    Write-Warning "Could not delete $($file.Name): $($_.Exception.Message)"
                }
            }
            
            # Small pause between batches
            Start-Sleep -Milliseconds 500
        }
        
        Write-Success "Deleted $deletedCount MSP files, freed $([math]::Round($deletedSize/1GB, 2)) GB"
        
        return @{
            FilesFound = $oldMspFiles.Count
            TotalSizeGB = [math]::Round($totalSizeToDelete/1GB, 2)
            FilesDeleted = $deletedCount
            SizeDeletedGB = [math]::Round($deletedSize/1GB, 2)
        }
    } catch {
        Write-Error "Error during MSP file cleanup: $($_.Exception.Message)"
        return @{
            FilesFound = 0
            TotalSizeGB = 0
            FilesDeleted = 0
            SizeDeletedGB = 0
        }
    }
}

function Wait-ForProcessCompletion {
    param(
        [string]$Computer,
        [string]$ProcessName,
        [int]$TimeoutMinutes = 30
    )
    
    $timeout = (Get-Date).AddMinutes($TimeoutMinutes)
    
    do {
        Start-Sleep -Seconds 10
        $processes = Get-WmiObject -Class Win32_Process -ComputerName $Computer | Where-Object {$_.Name -eq $ProcessName}
        
        if ($processes) {
            Write-Progress "$ProcessName still running... (will timeout at $($timeout.ToString('HH:mm:ss')))"
        } else {
            Write-Success "$ProcessName completed"
            return $true
        }
    } while ((Get-Date) -lt $timeout)
    
    Write-Warning "$ProcessName did not complete within $TimeoutMinutes minutes"
    return $false
}

function Invoke-ComprehensiveCleanup {
    param([string]$Computer)
    
    Write-Header "Starting Comprehensive Cleanup"
    
    $processes = @()
    
    # 1. DISM Component Cleanup
    $processId = Start-RemoteCleanupProcess -Computer $Computer -ProcessName "dism.exe" -Arguments "/online /cleanup-image /startcomponentcleanup /resetbase" -Description "DISM Component Cleanup with Reset Base"
    if ($processId) { $processes += @{Name="dism.exe"; Description="DISM Cleanup"} }
    
    # 2. Windows Update Cache Cleanup
    $wuScript = "Stop-Service wuauserv -Force; Stop-Service cryptSvc -Force; Stop-Service bits -Force; Remove-Item C:\Windows\SoftwareDistribution -Recurse -Force -ErrorAction SilentlyContinue; Start-Service wuauserv; Start-Service cryptSvc; Start-Service bits"
    $processId = Start-RemoteCleanupProcess -Computer $Computer -ProcessName "powershell.exe" -Arguments "-Command `"$wuScript`"" -Description "Windows Update Cache Cleanup"
    
    # 3. Storage Sense Cleanup
    $ssScript = "cleanmgr.exe /sagerun:1"
    $processId = Start-RemoteCleanupProcess -Computer $Computer -ProcessName "cmd.exe" -Arguments "/c `"$ssScript`"" -Description "Storage Sense Cleanup"
    
    # Wait for processes to complete
    foreach ($process in $processes) {
        Wait-ForProcessCompletion -Computer $Computer -ProcessName $process.Name -TimeoutMinutes 20
    }
    
    # 4. Manual MSP File Cleanup
    Write-Progress "Starting manual MSP file cleanup..."
    $mspCleanup = Remove-OldMSPFiles -Computer $Computer -AgeDays $Script:VeryOldFileAgeDays -MaxFilesToDelete 150
    
    if ($mspCleanup.SizeDeletedGB -lt 20 -and $mspCleanup.FilesFound -gt $mspCleanup.FilesDeleted) {
        Write-Progress "First cleanup pass completed. Starting second pass with newer files..."
        $mspCleanup2 = Remove-OldMSPFiles -Computer $Computer -AgeDays $Script:OldFileAgeDays -MaxFilesToDelete 100
        $mspCleanup.FilesDeleted += $mspCleanup2.FilesDeleted
        $mspCleanup.SizeDeletedGB += $mspCleanup2.SizeDeletedGB
    }
    
    return $mspCleanup
}

function Show-CleanupSummary {
    param(
        [string]$Computer,
        [object]$BeforeDisk,
        [object]$AfterDisk,
        [object]$MSPCleanup
    )
    
    Write-Header "Cleanup Summary for $Computer"
    
    $cDriveBefore = $BeforeDisk | Where-Object {$_.Drive -eq "C:"}
    $cDriveAfter = $AfterDisk | Where-Object {$_.Drive -eq "C:"}
    
    if ($cDriveBefore -and $cDriveAfter) {
        $spaceRecovered = $cDriveAfter.FreeSpaceGB - $cDriveBefore.FreeSpaceGB
        
        Write-Host ""
        Write-ColorOutput "DISK SPACE RESULTS:" -Color "Cyan"
        Write-Host ""
        Write-ColorOutput "Before Cleanup:" -Color "White"
        Write-ColorOutput "  Free Space: $($cDriveBefore.FreeSpaceGB) GB ($($cDriveBefore.PercentFree)%)" -Color "White"
        Write-ColorOutput "  Status: $($cDriveBefore.Status)" -Color $(if ($cDriveBefore.Status -eq "CRITICAL") { "Red" } elseif ($cDriveBefore.Status -eq "LOW") { "Yellow" } else { "Green" })
        
        Write-Host ""
        Write-ColorOutput "After Cleanup:" -Color "White"
        Write-ColorOutput "  Free Space: $($cDriveAfter.FreeSpaceGB) GB ($($cDriveAfter.PercentFree)%)" -Color "White"
        Write-ColorOutput "  Status: $($cDriveAfter.Status)" -Color $(if ($cDriveAfter.Status -eq "CRITICAL") { "Red" } elseif ($cDriveAfter.Status -eq "LOW") { "Yellow" } else { "Green" })
        
        Write-Host ""
        Write-ColorOutput "SPACE RECOVERED: $([math]::Round($spaceRecovered, 2)) GB" -Color "Green"
        
        if ($MSPCleanup) {
            Write-Host ""
            Write-ColorOutput "MSP FILE CLEANUP:" -Color "Cyan"
            Write-ColorOutput "  Files Deleted: $($MSPCleanup.FilesDeleted)" -Color "White"
            Write-ColorOutput "  Space Freed: $($MSPCleanup.SizeDeletedGB) GB" -Color "Green"
        }
        
        Write-Host ""
        if ($cDriveAfter.PercentFree -ge $Script:MinimumFreeSpacePercent) {
            Write-Success "Disk space is now at a healthy level!"
        } elseif ($cDriveAfter.PercentFree -ge $Script:CriticalFreeSpacePercent) {
            Write-Warning "Disk space improved but still low. Consider additional cleanup."
        } else {
            Write-Error "Disk space is still critical. Manual intervention may be required."
        }
    }
}

function New-MonitoringTask {
    param([string]$Computer)
    
    if ($DryRun) {
        Write-Warning "[DRY RUN] Would create monitoring scheduled task"
        return
    }
    
    Write-Progress "Creating monthly cleanup scheduled task..."
    
    $taskScript = "schtasks /create /tn `"Monthly Disk Cleanup`" /tr `"dism.exe /online /cleanup-image /startcomponentcleanup`" /sc monthly /ru system /f"
    
    try {
        $result = Invoke-WmiMethod -Class Win32_Process -Name Create -ArgumentList "cmd.exe /c `"$taskScript`"" -ComputerName $Computer
        if ($result.ReturnValue -eq 0) {
            Write-Success "Monthly cleanup task created successfully"
        } else {
            Write-Warning "Failed to create scheduled task. Return code: $($result.ReturnValue)"
        }
    } catch {
        Write-Warning "Could not create scheduled task: $($_.Exception.Message)"
    }
}

# Main script execution
try {
    Write-Header "Remote Disk Space Cleanup Tool v1.0"
    
    # Get computer name
    $targetComputer = Get-ComputerNameInput
    Write-Progress "Target computer: $targetComputer"
    
    # Verify connectivity
    if (-not $SkipVerification) {
        if (-not (Test-ComputerConnectivity -Computer $targetComputer)) {
            Write-Error "Cannot establish connection to $targetComputer. Exiting."
            exit 1
        }
    }
    
    # Get initial disk space
    Write-Header "Initial Analysis"
    $initialDiskInfo = Get-DiskSpaceInfo -Computer $targetComputer
    if (-not $initialDiskInfo) {
        Write-Error "Could not retrieve disk information. Exiting."
        exit 1
    }
    
    Write-Host ""
    Write-ColorOutput "DISK SPACE STATUS:" -Color "White"
    $initialDiskInfo | ForEach-Object {
        $statusColor = switch ($_.Status) {
            "CRITICAL" { "Red" }
            "LOW" { "Yellow" }
            "OK" { "Green" }
            default { "White" }
        }
        Write-ColorOutput "$($_.Drive) $($_.FreeSpaceGB) GB free ($($_.PercentFree)%) - $($_.Status)" -Color $statusColor
    }
    
    # Check if cleanup is needed
    $cDrive = $initialDiskInfo | Where-Object {$_.Drive -eq "C:"}
    if (-not $cDrive -or $cDrive.PercentFree -gt $Script:MinimumFreeSpacePercent) {
        Write-Success "C: drive has sufficient free space ($($cDrive.PercentFree)%). No cleanup needed."
        
        if (-not $DryRun) {
            $continue = Read-Host "Continue with analysis anyway? (y/N)"
            if ($continue -notmatch "^[yY]") {
                Write-Progress "Exiting at user request."
                exit 0
            }
        }
    }
    
    # Analyze directory sizes
    Write-Host ""
    $dirSizes = Get-DirectorySizes -Computer $targetComputer
    if ($dirSizes) {
        Write-ColorOutput "LARGEST DIRECTORIES:" -Color "White"
        $dirSizes | ForEach-Object {
            Write-ColorOutput "$($_.Directory): $($_.SizeGB) GB" -Color "White"
        }
    }
    
    # Analyze Windows Installer
    Write-Host ""
    $installerAnalysis = Get-WindowsInstallerAnalysis -Computer $targetComputer
    if ($installerAnalysis) {
        Write-ColorOutput "WINDOWS INSTALLER ANALYSIS:" -Color "White"
        Write-ColorOutput "Total Size: $($installerAnalysis.TotalSizeGB) GB" -Color "White"
        Write-ColorOutput "MSI Files: $($installerAnalysis.MSIFiles)" -Color "White"
        Write-ColorOutput "MSP Files: $($installerAnalysis.MSPFiles)" -Color "White"
        Write-ColorOutput "Old MSP Files (>$Script:OldFileAgeDays days): $($installerAnalysis.OldMSPFiles) files, $($installerAnalysis.OldMSPSizeGB) GB" -Color "Yellow"
        Write-ColorOutput "Very Old MSP Files (>$Script:VeryOldFileAgeDays days): $($installerAnalysis.VeryOldMSPFiles) files, $($installerAnalysis.VeryOldMSPSizeGB) GB" -Color "Red"
        
        if ($installerAnalysis.TotalSizeGB -gt 50) {
            Write-Warning "Windows Installer directory is unusually large!"
        }
    }
    
    # Perform cleanup if needed
    if ($cDrive.PercentFree -le $Script:MinimumFreeSpacePercent -or $DryRun) {
        Write-Host ""
        if (-not $DryRun) {
            $cleanup = Read-Host "Proceed with cleanup? (Y/n)"
            if ($cleanup -match "^[nN]") {
                Write-Progress "Cleanup cancelled by user."
                exit 0
            }
        }
        
        # Run comprehensive cleanup
        $mspCleanupResult = Invoke-ComprehensiveCleanup -Computer $targetComputer
        
        # Get final disk space
        Write-Header "Final Analysis"
        Start-Sleep -Seconds 5  # Allow time for cleanup to reflect
        $finalDiskInfo = Get-DiskSpaceInfo -Computer $targetComputer
        
        # Show summary
        Show-CleanupSummary -Computer $targetComputer -BeforeDisk $initialDiskInfo -AfterDisk $finalDiskInfo -MSPCleanup $mspCleanupResult
        
        # Offer to create monitoring task
        if (-not $DryRun) {
            Write-Host ""
            $createTask = Read-Host "Create monthly cleanup scheduled task? (Y/n)"
            if ($createTask -notmatch "^[nN]") {
                New-MonitoringTask -Computer $targetComputer
            }
        }
    }
    
    Write-Host ""
    Write-Success "Script completed successfully!"
    
} catch {
    Write-Error "Script failed: $($_.Exception.Message)"
    Write-Error "Line: $($_.InvocationInfo.ScriptLineNumber)"
    exit 1
}
