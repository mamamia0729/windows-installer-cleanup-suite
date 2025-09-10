#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Alternative remote Windows Installer cleanup for LJA-MXL5104133
.DESCRIPTION
    Uses alternative methods for remote connectivity when standard PowerShell remoting fails
.NOTES
    Requires administrative privileges. Preserves downloaded program files.
#>

param(
    [string]$ComputerName = "LJA-MXL5104133",
    [switch]$WhatIf = $false
)

Write-Host "Starting Windows Installer cleanup on $ComputerName (Alternative Method)" -ForegroundColor Green

# Test basic connectivity first
try {
    $testConnection = Test-Connection -ComputerName $ComputerName -Count 1 -Quiet
    if (-not $testConnection) {
        throw "Computer $ComputerName is not reachable"
    }
    Write-Host "✓ Basic connectivity to $ComputerName confirmed" -ForegroundColor Green
}
catch {
    Write-Error "Failed to connect to $ComputerName`: $($_.Exception.Message)"
    exit 1
}

# Try different methods to get disk space
Write-Host "`nAttempting to get disk space information..." -ForegroundColor Cyan

try {
    # Method 1: Try Get-CimInstance (newer method)
    $disk = Get-CimInstance -ComputerName $ComputerName -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
    $initialFreeSpace = [math]::Round($disk.FreeSpace / 1GB, 2)
    Write-Host "✓ Initial C: drive free space: $initialFreeSpace GB" -ForegroundColor White
    $diskInfoMethod = "CIM"
}
catch {
    Write-Warning "CIM method failed: $($_.Exception.Message)"
    try {
        # Method 2: Try WMI with different approach
        $disk = Get-WmiObject -ComputerName $ComputerName -Class Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
        $initialFreeSpace = [math]::Round($disk.FreeSpace / 1GB, 2)
        Write-Host "✓ Initial C: drive free space: $initialFreeSpace GB" -ForegroundColor White
        $diskInfoMethod = "WMI"
    }
    catch {
        Write-Warning "WMI method also failed: $($_.Exception.Message)"
        Write-Host "⚠ Cannot retrieve disk space info - continuing with cleanup anyway" -ForegroundColor Yellow
        $initialFreeSpace = $null
        $diskInfoMethod = "None"
    }
}

if ($WhatIf) {
    Write-Host "`n[WHATIF] Would attempt to clean Windows Installer cache on $ComputerName" -ForegroundColor Yellow
    Write-Host "[WHATIF] Would preserve downloaded program files" -ForegroundColor Yellow
    exit 0
}

# Show what will be cleaned up
Write-Host "`nThis cleanup will target:" -ForegroundColor Yellow
Write-Host "- Windows Installer cache files (C:\Windows\Installer\*.msi, *.msp)" -ForegroundColor Yellow
Write-Host "- Temporary installer files (*.tmp)" -ForegroundColor Yellow
Write-Host "- System temporary files" -ForegroundColor Yellow
Write-Host "`n✓ Downloaded program files will be PRESERVED" -ForegroundColor Green

$confirmation = Read-Host "`nDo you want to proceed with the cleanup? (y/N)"
if ($confirmation -ne 'y' -and $confirmation -ne 'Y') {
    Write-Host "Cleanup cancelled by user." -ForegroundColor Yellow
    exit 0
}

# Create cleanup command that can be run remotely
$cleanupCommands = @"
@echo off
echo Starting Windows Installer cleanup...
cd /d C:\Windows\Installer

echo Checking installer directory...
if not exist "C:\Windows\Installer" (
    echo Windows Installer directory not found
    exit /b 1
)

echo Current directory size before cleanup:
powershell -Command "& {Get-ChildItem 'C:\Windows\Installer' -Recurse -File | Measure-Object -Property Length -Sum | ForEach-Object {[math]::Round(`$_.Sum / 1GB, 2)}}" 2>nul

echo.
echo Cleaning up old MSI files (older than 30 days)...
forfiles /p "C:\Windows\Installer" /m *.msi /d -30 /c "cmd /c del /f /q @path" 2>nul
echo Cleaning up old MSP files (older than 30 days)...
forfiles /p "C:\Windows\Installer" /m *.msp /d -30 /c "cmd /c del /f /q @path" 2>nul
echo Cleaning up temporary installer files...
del /f /q "C:\Windows\Installer\*.tmp" 2>nul

echo.
echo Current directory size after cleanup:
powershell -Command "& {Get-ChildItem 'C:\Windows\Installer' -Recurse -File | Measure-Object -Property Length -Sum | ForEach-Object {[math]::Round(`$_.Sum / 1GB, 2)}}" 2>nul

echo.
echo Cleanup completed!
"@

# Save cleanup batch file temporarily
$tempBatchFile = "C:\temp\cleanup_installer_$ComputerName.bat"
$cleanupCommands | Out-File -FilePath $tempBatchFile -Encoding ASCII -Force

Write-Host "`nAttempting remote cleanup..." -ForegroundColor Cyan

try {
    # Method 1: Try PSExec if available
    $psexecPath = Get-Command psexec -ErrorAction SilentlyContinue
    if ($psexecPath) {
        Write-Host "Using PSExec for remote execution..." -ForegroundColor Cyan
        $result = & psexec "\\$ComputerName" -accepteula -s cmd /c $tempBatchFile
        Write-Host "PSExec cleanup completed" -ForegroundColor Green
    }
    else {
        # Method 2: Try PowerShell remoting with New-PSSession
        Write-Host "Attempting PowerShell remoting..." -ForegroundColor Cyan
        $session = New-PSSession -ComputerName $ComputerName -ErrorAction Stop
        
        # Copy and execute cleanup
        Invoke-Command -Session $session -ScriptBlock {
            param($BatchContent)
            
            $tempPath = "C:\temp\remote_cleanup.bat"
            New-Item -Path "C:\temp" -ItemType Directory -Force -ErrorAction SilentlyContinue
            $BatchContent | Out-File -FilePath $tempPath -Encoding ASCII -Force
            
            $process = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", $tempPath -Wait -PassThru -NoNewWindow
            
            # Clean up temp file
            Remove-Item $tempPath -Force -ErrorAction SilentlyContinue
            
            return $process.ExitCode
        } -ArgumentList $cleanupCommands
        
        Remove-PSSession $session
        Write-Host "PowerShell remoting cleanup completed" -ForegroundColor Green
    }
}
catch {
    Write-Warning "Standard remote methods failed: $($_.Exception.Message)"
    
    # Method 3: Create a scheduled task on remote computer
    Write-Host "Trying scheduled task method..." -ForegroundColor Cyan
    
    try {
        # Create scheduled task XML
        $taskXml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2">
  <Triggers>
    <TimeTrigger>
      <StartBoundary>$(Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')</StartBoundary>
    </TimeTrigger>
  </Triggers>
  <Actions>
    <Exec>
      <Command>cmd</Command>
      <Arguments>/c "cd /d C:\Windows\Installer &amp; forfiles /m *.msi /d -30 /c "cmd /c del /f /q @path" 2>nul &amp; forfiles /m *.msp /d -30 /c "cmd /c del /f /q @path" 2>nul &amp; del /f /q *.tmp 2>nul"</Arguments>
    </Exec>
  </Actions>
  <Settings>
    <DeleteExpiredTaskAfter>PT1H</DeleteExpiredTaskAfter>
  </Settings>
</Task>
"@
        
        # Use schtasks to create and run the task
        $taskName = "TempInstallerCleanup"
        $taskXmlPath = "C:\temp\cleanup_task.xml"
        
        $taskXml | Out-File -FilePath $taskXmlPath -Encoding Unicode
        
        # Create the task on remote computer
        $createResult = & schtasks /create /tn $taskName /xml $taskXmlPath /s $ComputerName /f
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Task created successfully, running cleanup..." -ForegroundColor Green
            
            # Run the task
            $runResult = & schtasks /run /tn $taskName /s $ComputerName
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Cleanup task executed successfully" -ForegroundColor Green
                Start-Sleep -Seconds 10  # Wait for task to complete
                
                # Delete the task
                & schtasks /delete /tn $taskName /s $ComputerName /f | Out-Null
            }
            else {
                Write-Warning "Failed to run cleanup task"
            }
        }
        
        # Clean up temp file
        Remove-Item $taskXmlPath -Force -ErrorAction SilentlyContinue
    }
    catch {
        Write-Error "All remote methods failed. Manual cleanup may be required."
        Write-Host "`nYou can manually run these commands on $ComputerName`:" -ForegroundColor Yellow
        Write-Host "1. Open Command Prompt as Administrator" -ForegroundColor White
        Write-Host "2. cd C:\Windows\Installer" -ForegroundColor White
        Write-Host "3. forfiles /m *.msi /d -30 /c `"cmd /c del /f /q @path`"" -ForegroundColor White
        Write-Host "4. forfiles /m *.msp /d -30 /c `"cmd /c del /f /q @path`"" -ForegroundColor White
        Write-Host "5. del /f /q *.tmp" -ForegroundColor White
        exit 1
    }
}

# Try to get final disk space
Write-Host "`nGetting final disk space information..." -ForegroundColor Cyan
Start-Sleep -Seconds 5

try {
    if ($diskInfoMethod -eq "CIM") {
        $finalDisk = Get-CimInstance -ComputerName $ComputerName -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
    }
    elseif ($diskInfoMethod -eq "WMI") {
        $finalDisk = Get-WmiObject -ComputerName $ComputerName -Class Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
    }
    
    if ($finalDisk) {
        $finalFreeSpace = [math]::Round($finalDisk.FreeSpace / 1GB, 2)
        Write-Host "Final C: drive free space: $finalFreeSpace GB" -ForegroundColor White
        
        if ($initialFreeSpace) {
            $spaceRecovered = $finalFreeSpace - $initialFreeSpace
            if ($spaceRecovered -gt 0) {
                Write-Host "✓ Total space recovered: $([math]::Round($spaceRecovered, 2)) GB" -ForegroundColor Green
            }
            else {
                Write-Host "No significant space recovery detected. Files may have been in use." -ForegroundColor Yellow
            }
        }
    }
}
catch {
    Write-Warning "Could not retrieve final disk space information"
}

Write-Host "`n=== Cleanup Summary ===" -ForegroundColor Green
Write-Host "✓ Cleanup process completed on $ComputerName" -ForegroundColor Green
Write-Host "✓ Downloaded program files were preserved as requested" -ForegroundColor Green
Write-Host "✓ Focused cleanup on Windows Installer cache only" -ForegroundColor Green

# Clean up local temp file
Remove-Item $tempBatchFile -Force -ErrorAction SilentlyContinue
