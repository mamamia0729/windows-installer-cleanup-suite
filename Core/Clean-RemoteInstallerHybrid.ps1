# Clean-RemoteInstallerHybrid.ps1
# Hybrid approach using UNC paths for file access and WMI for validation

param(
    [Parameter(Mandatory=$true)]
    [string]$ComputerName,
    
    [ValidateSet("List", "Clean", "Size")]
    [string]$Operation = "List",
    
    [ValidateSet("tmp", "msp", "mst", "msi", "all")]
    [string]$FileType = "tmp",
    
    [int]$OlderThanDays = 30,
    
    [switch]$WhatIf
)

function Test-RemoteAccess {
    param([string]$Computer)
    
    Write-Host "Testing remote access to $Computer..." -ForegroundColor Cyan
    
    # Test ping
    if (-not (Test-Connection -ComputerName $Computer -Count 1 -Quiet)) {
        throw "Cannot ping computer $Computer"
    }
    
    # Test admin share access
    $uncPath = "\\$Computer\c$"
    if (-not (Test-Path $uncPath)) {
        throw "Cannot access admin share $uncPath. Check permissions and firewall."
    }
    
    Write-Host "✓ Remote access confirmed" -ForegroundColor Green
}

function Get-RemoteInstallerFiles {
    param(
        [string]$Computer,
        [string]$Extension,
        [int]$DaysOld
    )
    
    $uncPath = "\\$Computer\c$\Windows\Installer"
    
    if (-not (Test-Path $uncPath)) {
        throw "Cannot access installer directory: $uncPath"
    }
    
    Write-Host "Scanning installer directory..." -ForegroundColor Cyan
    
    # Get files based on extension
    if ($Extension -eq "all") {
        $pattern = "*.*"
    } else {
        $pattern = "*.$Extension"
    }
    
    $files = Get-ChildItem -Path $uncPath -File -Filter $pattern -Force -ErrorAction SilentlyContinue
    
    # Filter by age if specified
    if ($DaysOld -gt 0) {
        $threshold = (Get-Date).AddDays(-$DaysOld)
        $files = $files | Where-Object { $_.LastWriteTime -lt $threshold }
    }
    
    return $files
}

function Show-FileSummary {
    param($Files, $Title)
    
    Write-Host "`n=== $Title ===" -ForegroundColor Green
    
    if (-not $Files -or $Files.Count -eq 0) {
        Write-Host "No files found matching criteria." -ForegroundColor Yellow
        return
    }
    
    $totalSize = ($Files | Measure-Object Length -Sum).Sum
    
    Write-Host "Files found: $($Files.Count)" -ForegroundColor White
    Write-Host "Total size: $([math]::Round($totalSize / 1MB, 2)) MB ($([math]::Round($totalSize / 1GB, 2)) GB)" -ForegroundColor White
    
    # Show largest files
    Write-Host "`nLargest files (Top 10):" -ForegroundColor Magenta
    $Files | Sort-Object Length -Descending | Select-Object -First 10 | ForEach-Object {
        $sizeMB = [math]::Round($_.Length / 1MB, 2)
        Write-Host "  $($_.Name) - $sizeMB MB - $($_.LastWriteTime.ToString('yyyy-MM-dd'))" -ForegroundColor Gray
    }
}

function Remove-RemoteFiles {
    param($Files, [bool]$PreviewOnly)
    
    if (-not $Files -or $Files.Count -eq 0) {
        Write-Host "No files to process." -ForegroundColor Yellow
        return
    }
    
    $totalSize = ($Files | Measure-Object Length -Sum).Sum
    
    Write-Host "`nFiles to $(if($PreviewOnly){'PREVIEW'}else{'DELETE'}):" -ForegroundColor $(if($PreviewOnly){'Yellow'}else{'Red'})
    Write-Host "Count: $($Files.Count)"
    Write-Host "Size: $([math]::Round($totalSize / 1GB, 2)) GB"
    
    if ($PreviewOnly) {
        Write-Host "`n--- PREVIEW MODE - No files will be deleted ---" -ForegroundColor Yellow
        $Files | Sort-Object Length -Descending | Select-Object -First 20 | ForEach-Object {
            $sizeMB = [math]::Round($_.Length / 1MB, 2)
            Write-Host "  WOULD DELETE: $($_.Name) ($sizeMB MB)" -ForegroundColor Gray
        }
        if ($Files.Count -gt 20) {
            Write-Host "  ... and $($Files.Count - 20) more files" -ForegroundColor Gray
        }
        return
    }
    
    # Actual deletion
    Write-Host "`n--- DELETION MODE ---" -ForegroundColor Red
    $confirm = Read-Host "Are you sure you want to delete $($Files.Count) files ($([math]::Round($totalSize / 1GB, 2)) GB)? Type 'DELETE' to confirm"
    
    if ($confirm -ne "DELETE") {
        Write-Host "Operation cancelled." -ForegroundColor Yellow
        return
    }
    
    $deleted = 0
    $errors = 0
    $sizeDeleted = 0
    
    foreach ($file in $Files) {
        try {
            $fileSize = $file.Length
            Remove-Item $file.FullName -Force
            Write-Host "  ✓ Deleted: $($file.Name)" -ForegroundColor Green
            $deleted++
            $sizeDeleted += $fileSize
        } catch {
            Write-Host "  ✗ Failed: $($file.Name) - $($_.Exception.Message)" -ForegroundColor Red
            $errors++
        }
    }
    
    Write-Host "`nDeletion Summary:" -ForegroundColor Magenta
    Write-Host "  Successfully deleted: $deleted files ($([math]::Round($sizeDeleted / 1GB, 2)) GB)" -ForegroundColor Green
    Write-Host "  Errors: $errors files" -ForegroundColor Red
}

# Main execution
try {
    Write-Host "=== Remote Windows Installer Cleanup ===" -ForegroundColor Green
    Write-Host "Computer: $ComputerName" -ForegroundColor White
    Write-Host "Operation: $Operation" -ForegroundColor White
    Write-Host "File Type: $FileType" -ForegroundColor White
    Write-Host "Older than: $OlderThanDays days" -ForegroundColor White
    Write-Host "Mode: $(if($WhatIf){'PREVIEW'}else{'EXECUTE'})" -ForegroundColor $(if($WhatIf){'Yellow'}else{'Red'})
    Write-Host "=" * 50 -ForegroundColor Green
    
    Test-RemoteAccess -Computer $ComputerName
    
    $files = Get-RemoteInstallerFiles -Computer $ComputerName -Extension $FileType -DaysOld $OlderThanDays
    
    switch ($Operation) {
        "List" {
            Show-FileSummary -Files $files -Title "File List"
        }
        "Size" {
            Show-FileSummary -Files $files -Title "Size Analysis"
        }
        "Clean" {
            Show-FileSummary -Files $files -Title "Cleanup Analysis"
            Remove-RemoteFiles -Files $files -PreviewOnly $WhatIf
        }
    }
    
} catch {
    Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host "`n=== Usage Examples ===" -ForegroundColor Cyan
Write-Host "List temp files:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerHybrid.ps1 -ComputerName LJA-5CD44542Y2 -Operation List -FileType tmp" -ForegroundColor Gray
Write-Host "`nPreview temp cleanup:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerHybrid.ps1 -ComputerName LJA-5CD44542Y2 -Operation Clean -FileType tmp -WhatIf" -ForegroundColor Gray
Write-Host "`nClean old MSP files:" -ForegroundColor Gray
Write-Host "  .\Clean-RemoteInstallerHybrid.ps1 -ComputerName LJA-5CD44542Y2 -Operation Clean -FileType msp -OlderThanDays 90" -ForegroundColor Gray
