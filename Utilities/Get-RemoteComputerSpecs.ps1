# Get-RemoteComputerSpecs.ps1
# Script to query and display remote computer specifications

param(
    [string]$ComputerName
)

function Get-RemoteComputerSpecs {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Computer
    )
    
    Write-Host "Gathering specifications for computer: $Computer" -ForegroundColor Green
    Write-Host "=" * 60 -ForegroundColor Yellow
    
    try {
        # Test connectivity first
        Write-Host "Testing connectivity..." -ForegroundColor Cyan
        if (-not (Test-Connection -ComputerName $Computer -Count 1 -Quiet)) {
            throw "Cannot reach computer $Computer"
        }
        
        # Get Computer System Information
        Write-Host "`nQuerying system information..." -ForegroundColor Cyan
        $computerSystem = Get-WmiObject -Class Win32_ComputerSystem -ComputerName $Computer -ErrorAction Stop
        
        # Get Processor Information
        Write-Host "Querying processor information..." -ForegroundColor Cyan
        $processor = Get-WmiObject -Class Win32_Processor -ComputerName $Computer -ErrorAction Stop
        
        # Get Operating System Information
        Write-Host "Querying operating system information..." -ForegroundColor Cyan
        $operatingSystem = Get-WmiObject -Class Win32_OperatingSystem -ComputerName $Computer -ErrorAction Stop
        
        # Get Storage Information
        Write-Host "Querying storage information..." -ForegroundColor Cyan
        $storage = Get-WmiObject -Class Win32_LogicalDisk -ComputerName $Computer -ErrorAction Stop
        
        # Get Graphics Information
        Write-Host "Querying graphics information..." -ForegroundColor Cyan
        $graphics = Get-WmiObject -Class Win32_VideoController -ComputerName $Computer -ErrorAction Stop
        
        # Display Results
        Write-Host "`n" + "=" * 60 -ForegroundColor Yellow
        Write-Host "COMPUTER SPECIFICATIONS FOR: $($computerSystem.Name.ToUpper())" -ForegroundColor Green
        Write-Host "=" * 60 -ForegroundColor Yellow
        
        # System Overview
        Write-Host "`nSYSTEM OVERVIEW:" -ForegroundColor Magenta
        Write-Host "  Computer Name    : $($computerSystem.Name)"
        Write-Host "  Domain           : $($computerSystem.Domain)"
        Write-Host "  Manufacturer     : $($computerSystem.Manufacturer)"
        Write-Host "  Model            : $($computerSystem.Model)"
        Write-Host "  System Type      : $($computerSystem.SystemType)"
        
        # Operating System
        Write-Host "`nOPERATING SYSTEM:" -ForegroundColor Magenta
        Write-Host "  OS Name          : $($operatingSystem.Caption)"
        Write-Host "  Version          : $($operatingSystem.Version)"
        Write-Host "  Architecture     : $($operatingSystem.OSArchitecture)"
        $installDate = [Management.ManagementDateTimeConverter]::ToDateTime($operatingSystem.InstallDate)
        Write-Host "  Install Date     : $($installDate.ToString('yyyy-MM-dd HH:mm:ss'))"
        
        # Processor
        Write-Host "`nPROCESSOR:" -ForegroundColor Magenta
        Write-Host "  CPU Name         : $($processor.Name)"
        Write-Host "  Cores            : $($processor.NumberOfCores) physical cores"
        Write-Host "  Logical Proc.    : $($processor.NumberOfLogicalProcessors) threads"
        Write-Host "  Base Clock       : $($processor.MaxClockSpeed) MHz"
        
        # Memory
        Write-Host "`nMEMORY:" -ForegroundColor Magenta
        $totalRAM = [math]::Round($computerSystem.TotalPhysicalMemory / 1GB, 2)
        Write-Host "  Total RAM        : $totalRAM GB"
        
        # Storage
        Write-Host "`nSTORAGE:" -ForegroundColor Magenta
        foreach ($disk in $storage) {
            if ($disk.Size) {
                $totalSize = [math]::Round($disk.Size / 1GB, 2)
                $freeSpace = [math]::Round($disk.FreeSpace / 1GB, 2)
                $usedSpace = [math]::Round(($disk.Size - $disk.FreeSpace) / 1GB, 2)
                Write-Host "  Drive $($disk.DeviceID)        : $totalSize GB total, $usedSpace GB used, $freeSpace GB free"
            }
        }
        
        # Graphics
        Write-Host "`nGRAPHICS:" -ForegroundColor Magenta
        foreach ($gpu in $graphics) {
            if ($gpu.Name) {
                Write-Host "  GPU Name         : $($gpu.Name)"
                if ($gpu.AdapterRAM -and $gpu.AdapterRAM -gt 0) {
                    $vram = [math]::Round($gpu.AdapterRAM / 1GB, 2)
                    Write-Host "  Video Memory     : $vram GB"
                }
                if ($gpu.VideoModeDescription) {
                    Write-Host "  Current Mode     : $($gpu.VideoModeDescription)"
                }
            }
        }
        
        Write-Host "`n" + "=" * 60 -ForegroundColor Yellow
        Write-Host "Query completed successfully!" -ForegroundColor Green
        
    } catch {
        Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Please ensure:" -ForegroundColor Yellow
        Write-Host "  1. The computer name is correct" -ForegroundColor Yellow
        Write-Host "  2. The remote computer is powered on and accessible" -ForegroundColor Yellow
        Write-Host "  3. You have appropriate permissions to query the remote system" -ForegroundColor Yellow
        Write-Host "  4. Windows Management Instrumentation (WMI) is enabled on the target" -ForegroundColor Yellow
    }
}

# Main execution
if ($ComputerName) {
    # If computer name provided as parameter
    Get-RemoteComputerSpecs -Computer $ComputerName
} else {
    # Prompt for computer name
    do {
        $computerName = Read-Host "`nEnter the remote computer name (or 'quit' to exit)"
        
        if ($computerName.ToLower() -eq 'quit' -or $computerName.ToLower() -eq 'q') {
            Write-Host "Exiting..." -ForegroundColor Yellow
            break
        }
        
        if ([string]::IsNullOrWhiteSpace($computerName)) {
            Write-Host "Please enter a valid computer name." -ForegroundColor Red
            continue
        }
        
        Get-RemoteComputerSpecs -Computer $computerName
        
        $continue = Read-Host "`nWould you like to query another computer? (y/n)"
        
    } while ($continue.ToLower() -eq 'y' -or $continue.ToLower() -eq 'yes')
}
