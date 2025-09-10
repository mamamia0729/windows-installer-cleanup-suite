# Clean-RemoteInstallerWMI.ps1
# Script to clean Windows Installer directory on remote computer using WMI

param(
    [Parameter(Mandatory=$true)]
    [string]$ComputerName,
    
    [string]$FileType = "tmp",
    
    [int]$OlderThanDays = 30,
    
    [switch]$WhatIf
)

function Clean-RemoteInstallerFiles {
    param(
        [string]$Computer,
        [string]$Extension,
        [int]$DaysOld,
        [bool]$PreviewOnly
    )
    
    Write-Host "Connecting to computer: $Computer" -ForegroundColor Green
    Write-Host "Target directory: C:\Windows\Installer" -ForegroundColor Cyan
    Write-Host "File type: *.$Extension" -ForegroundColor Cyan
    Write-Host "Older than: $DaysOld days" -ForegroundColor Cyan
    Write-Host "Mode: $(if($PreviewOnly){'PREVIEW ONLY'}else{'DELETE MODE'})" -ForegroundColor $(if($PreviewOnly){'Yellow'}else{'Red'})
    Write-Host "=" * 60 -ForegroundColor Yellow
    
    try {
        # Test connectivity
        if (-not (Test-Connection -ComputerName $Computer -Count 1 -Quiet)) {
            throw "Cannot reach computer $Computer"
        }
        
        # Calculate date threshold
        $threshold = (Get-Date).AddDays(-$DaysOld)
        $wmiDate = [Management.ManagementDateTimeConverter]::ToDmtfDateTime($threshold)
        
        # Build WMI filter
        $filter = "Path='C:\\Windows\\Installer\\'"
        if ($Extension -ne "*") {
            $filter += " AND Extension='$Extension'"
        }
        $filter += " AND LastModified < '$wmiDate'"
        
        Write-Host "Querying files with filter: $filter" -ForegroundColor Cyan
        
        # Get files using WMI
        $files = Get-WmiObject -ComputerName $Computer -Class CIM_DataFile -Filter $filter
        
        if (-not $files) {
            Write-Host "No files found matching criteria." -ForegroundColor Green
            return
        }
        
        $totalSize = 0
        $fileCount = 0
        
        Write-Host "`nFiles to process:" -ForegroundColor Magenta
        
        foreach ($file in $files) {
            $fileCount++
            $totalSize += $file.FileSize
            $fileName = Split-Path $file.Name -Leaf
            $fileSizeMB = [math]::Round($file.FileSize / 1MB, 2)
            $lastModified = [Management.ManagementDateTimeConverter]::ToDateTime($file.LastModified)
            
            Write-Host "  $fileName ($fileSizeMB MB) - Modified: $($lastModified.ToString('yyyy-MM-dd'))"
            
            if (-not $PreviewOnly) {
                try {
                    $result = $file.Delete()
                    if ($result.ReturnValue -eq 0) {
                        Write-Host "    ✓ Deleted successfully" -ForegroundColor Green
                    } else {
                        Write-Host "    ✗ Delete failed (Return code: $($result.ReturnValue))" -ForegroundColor Red
                    }
                } catch {
                    Write-Host "    ✗ Delete error: $($_.Exception.Message)" -ForegroundColor Red
                }
            }
        }
        
        Write-Host "`n" + "=" * 60 -ForegroundColor Yellow
        Write-Host "Summary:" -ForegroundColor Green
        Write-Host "  Files found: $fileCount"
        Write-Host "  Total size: $([math]::Round($totalSize / 1GB, 2)) GB"
        
        if ($PreviewOnly) {
            Write-Host "  Status: PREVIEW MODE - No files were deleted" -ForegroundColor Yellow
        } else {
            Write-Host "  Status: DELETE MODE - Files processed" -ForegroundColor Red
        }
        
    } catch {
        Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
    }
}

# Execute the cleanup
Clean-RemoteInstallerFiles -Computer $ComputerName -Extension $FileType -DaysOld $OlderThanDays -PreviewOnly $WhatIf

Write-Host "`nUsage Examples:" -ForegroundColor Cyan
Write-Host "  # Preview temp files cleanup:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerWMI.ps1 -ComputerName LJA-5CD44542Y2 -FileType tmp -WhatIf" -ForegroundColor Gray
Write-Host "`n  # Actually delete temp files older than 30 days:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerWMI.ps1 -ComputerName LJA-5CD44542Y2 -FileType tmp -OlderThanDays 30" -ForegroundColor Gray
Write-Host "`n  # Preview MSP patch files cleanup:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerWMI.ps1 -ComputerName LJA-5CD44542Y2 -FileType msp -OlderThanDays 90 -WhatIf" -ForegroundColor Gray
