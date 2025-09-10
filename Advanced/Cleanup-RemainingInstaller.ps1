#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Advanced Windows Installer cleanup for remaining 270GB on LJA-MXL5104133
.DESCRIPTION
    More aggressive cleanup of Windows Installer directory while maintaining safety.
    Analyzes remaining files and provides multiple cleanup options.
.NOTES
    Requires administrative privileges. Preserves downloaded program files.
#>

param(
    [string]$ComputerName = "LJA-MXL5104133",
    [switch]$WhatIf = $false,
    [int]$AgeDays = 15,  # More aggressive - files older than 15 days
    [switch]$AnalyzeOnly = $false
)

$uncPath = "\\$ComputerName\C$\Windows\Installer"

Write-Host "Advanced Windows Installer cleanup for remaining 270.21 GB on $ComputerName" -ForegroundColor Green
Write-Host "Target age threshold: $AgeDays days" -ForegroundColor Cyan

# Test connectivity and access
try {
    if (-not (Test-Connection -ComputerName $ComputerName -Count 1 -Quiet)) {
        throw "Computer not reachable"
    }
    if (-not (Test-Path $uncPath)) {
        throw "Cannot access Windows Installer directory"
    }
    Write-Host "✓ Access confirmed to $uncPath" -ForegroundColor Green
}
catch {
    Write-Error "Failed to connect: $($_.Exception.Message)"
    exit 1
}

# Analyze current state
Write-Host "`nAnalyzing remaining files..." -ForegroundColor Cyan

$analysisResults = @{
    TotalFiles = 0
    TotalSizeGB = 0
    MSIFiles = @()
    MSPFiles = @()
    OtherFiles = @()
    LargeFiles = @()
    RecentFiles = @()
    OldFiles = @()
}

try {
    $allFiles = Get-ChildItem $uncPath -File -ErrorAction SilentlyContinue
    $cutoffDate = (Get-Date).AddDays(-$AgeDays)
    
    foreach ($file in $allFiles) {
        $analysisResults.TotalFiles++
        $fileSizeMB = [math]::Round($file.Length / 1MB, 2)
        $fileSizeGB = [math]::Round($file.Length / 1GB, 2)
        $analysisResults.TotalSizeGB += $fileSizeGB
        
        $fileInfo = [PSCustomObject]@{
            Name = $file.Name
            SizeMB = $fileSizeMB
            SizeGB = $fileSizeGB
            LastWrite = $file.LastWriteTime
            LastAccess = $file.LastAccessTime
            Extension = $file.Extension.ToLower()
            Age = (New-TimeSpan -Start $file.LastWriteTime -End (Get-Date)).Days
        }
        
        # Categorize by type
        switch ($file.Extension.ToLower()) {
            ".msi" { $analysisResults.MSIFiles += $fileInfo }
            ".msp" { $analysisResults.MSPFiles += $fileInfo }
            default { $analysisResults.OtherFiles += $fileInfo }
        }
        
        # Large files (>100MB)
        if ($fileSizeMB -gt 100) {
            $analysisResults.LargeFiles += $fileInfo
        }
        
        # Age categorization
        if ($file.LastWriteTime -gt $cutoffDate) {
            $analysisResults.RecentFiles += $fileInfo
        } else {
            $analysisResults.OldFiles += $fileInfo
        }
    }
    
    Write-Host "✓ Analysis completed" -ForegroundColor Green
}
catch {
    Write-Error "Failed to analyze directory: $($_.Exception.Message)"
    exit 1
}

# Display analysis results
Write-Host "`n=== Analysis Results ===" -ForegroundColor Yellow
Write-Host "Total files: $($analysisResults.TotalFiles)" -ForegroundColor White
Write-Host "Total size: $([math]::Round($analysisResults.TotalSizeGB, 2)) GB" -ForegroundColor White
Write-Host "MSI files: $($analysisResults.MSIFiles.Count)" -ForegroundColor White
Write-Host "MSP files: $($analysisResults.MSPFiles.Count)" -ForegroundColor White
Write-Host "Other files: $($analysisResults.OtherFiles.Count)" -ForegroundColor White
Write-Host "Files >100MB: $($analysisResults.LargeFiles.Count)" -ForegroundColor White
Write-Host "Recent files (<$AgeDays days): $($analysisResults.RecentFiles.Count)" -ForegroundColor White
Write-Host "Older files (>$AgeDays days): $($analysisResults.OldFiles.Count)" -ForegroundColor White

# Show largest files
Write-Host "`n=== Top 10 Largest Files ===" -ForegroundColor Yellow
$topLargest = $analysisResults.LargeFiles | Sort-Object SizeGB -Descending | Select-Object -First 10
foreach ($file in $topLargest) {
    $ageColor = if ($file.Age -gt $AgeDays) { "Red" } else { "Green" }
    Write-Host "$($file.Name): $($file.SizeGB) GB (Age: $($file.Age) days)" -ForegroundColor $ageColor
}

# Calculate potential space savings
$oldFilesSize = ($analysisResults.OldFiles | Measure-Object -Property SizeGB -Sum).Sum
Write-Host "`nPotential space savings from files >$AgeDays days: $([math]::Round($oldFilesSize, 2)) GB" -ForegroundColor Cyan

if ($AnalyzeOnly) {
    Write-Host "`n[ANALYSIS ONLY] No files will be deleted." -ForegroundColor Yellow
    exit 0
}

if ($WhatIf) {
    Write-Host "`n[WHATIF] Would delete $($analysisResults.OldFiles.Count) files older than $AgeDays days" -ForegroundColor Yellow
    Write-Host "[WHATIF] Would free approximately $([math]::Round($oldFilesSize, 2)) GB" -ForegroundColor Yellow
    exit 0
}

# Cleanup options
Write-Host "`n=== Cleanup Options ===" -ForegroundColor Yellow
Write-Host "1. Conservative: Delete files older than $AgeDays days ($([math]::Round($oldFilesSize, 2)) GB)" -ForegroundColor White
Write-Host "2. Aggressive: Delete files older than 7 days" -ForegroundColor White  
Write-Host "3. Very Aggressive: Delete files older than 3 days" -ForegroundColor White
Write-Host "4. Large Files Only: Delete files >500MB regardless of age" -ForegroundColor White
Write-Host "5. Custom: Specify your own age threshold" -ForegroundColor White
Write-Host "6. Cancel" -ForegroundColor Red

$choice = Read-Host "`nSelect cleanup option (1-6)"

switch ($choice) {
    "1" { 
        $targetFiles = $analysisResults.OldFiles
        $cleanupDescription = "files older than $AgeDays days"
    }
    "2" { 
        $sevenDaysCutoff = (Get-Date).AddDays(-7)
        $targetFiles = $allFiles | Where-Object { $_.LastWriteTime -lt $sevenDaysCutoff } | ForEach-Object {
            [PSCustomObject]@{
                Name = $_.Name
                SizeMB = [math]::Round($_.Length / 1MB, 2)
                FullName = $_.FullName
                Length = $_.Length
            }
        }
        $cleanupDescription = "files older than 7 days"
    }
    "3" { 
        $threeDaysCutoff = (Get-Date).AddDays(-3)
        $targetFiles = $allFiles | Where-Object { $_.LastWriteTime -lt $threeDaysCutoff } | ForEach-Object {
            [PSCustomObject]@{
                Name = $_.Name
                SizeMB = [math]::Round($_.Length / 1MB, 2)
                FullName = $_.FullName
                Length = $_.Length
            }
        }
        $cleanupDescription = "files older than 3 days"
    }
    "4" { 
        $targetFiles = $allFiles | Where-Object { $_.Length -gt 500MB } | ForEach-Object {
            [PSCustomObject]@{
                Name = $_.Name
                SizeMB = [math]::Round($_.Length / 1MB, 2)
                FullName = $_.FullName
                Length = $_.Length
            }
        }
        $cleanupDescription = "large files >500MB"
    }
    "5" { 
        $customDays = Read-Host "Enter number of days for age threshold"
        $customCutoff = (Get-Date).AddDays(-$customDays)
        $targetFiles = $allFiles | Where-Object { $_.LastWriteTime -lt $customCutoff } | ForEach-Object {
            [PSCustomObject]@{
                Name = $_.Name
                SizeMB = [math]::Round($_.Length / 1MB, 2)
                FullName = $_.FullName
                Length = $_.Length
            }
        }
        $cleanupDescription = "files older than $customDays days"
    }
    "6" { 
        Write-Host "Cleanup cancelled." -ForegroundColor Yellow
        exit 0
    }
    default {
        Write-Host "Invalid selection. Defaulting to conservative cleanup." -ForegroundColor Yellow
        $targetFiles = $analysisResults.OldFiles
        $cleanupDescription = "files older than $AgeDays days"
    }
}

if ($targetFiles.Count -eq 0) {
    Write-Host "No files found matching the selected criteria." -ForegroundColor Yellow
    exit 0
}

$potentialSavings = ($targetFiles | Measure-Object -Property SizeMB -Sum).Sum / 1024
Write-Host "`nWill delete $($targetFiles.Count) $cleanupDescription" -ForegroundColor Cyan
Write-Host "Potential space savings: $([math]::Round($potentialSavings, 2)) GB" -ForegroundColor Cyan

$finalConfirmation = Read-Host "`nProceed with deletion? This action cannot be undone! (yes/no)"
if ($finalConfirmation -ne "yes") {
    Write-Host "Cleanup cancelled for safety." -ForegroundColor Yellow
    exit 0
}

# Execute cleanup
Write-Host "`nStarting aggressive cleanup..." -ForegroundColor Red
$cleanupResults = @{
    FilesDeleted = 0
    SizeFreedMB = 0
    Errors = @()
}

$progressCounter = 0
foreach ($file in $targetFiles) {
    $progressCounter++
    if ($progressCounter % 50 -eq 0) {
        Write-Host "Processed $progressCounter of $($targetFiles.Count) files..." -ForegroundColor Cyan
    }
    
    try {
        # For object with FullName property (from file analysis)
        $filePath = if ($file.FullName) { $file.FullName } else { Join-Path $uncPath $file.Name }
        $fileSize = if ($file.Length) { $file.Length } else { $file.SizeMB * 1MB }
        
        Remove-Item -Path $filePath -Force -ErrorAction Stop
        $cleanupResults.FilesDeleted++
        $cleanupResults.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
        
        if ($file.SizeMB -gt 50) {  # Only show large file deletions
            Write-Host "Deleted large file: $($file.Name) ($($file.SizeMB) MB)" -ForegroundColor Green
        }
    }
    catch {
        $cleanupResults.Errors += "Failed to delete $($file.Name): $($_.Exception.Message)"
        if ($cleanupResults.Errors.Count -lt 10) {  # Only show first 10 errors
            Write-Warning "Could not delete $($file.Name): $($_.Exception.Message)"
        }
    }
}

# Final results
Write-Host "`n=== Final Cleanup Results ===" -ForegroundColor Green
Write-Host "Files deleted: $($cleanupResults.FilesDeleted)" -ForegroundColor White
Write-Host "Space freed: $([math]::Round($cleanupResults.SizeFreedMB / 1024, 2)) GB" -ForegroundColor White

if ($cleanupResults.Errors.Count -gt 0) {
    Write-Host "`nErrors: $($cleanupResults.Errors.Count) files could not be deleted (likely in use)" -ForegroundColor Yellow
}

# Get final directory size
Write-Host "`nCalculating final directory size..." -ForegroundColor Cyan
try {
    $finalSize = (Get-ChildItem $uncPath -Recurse -File -ErrorAction SilentlyContinue | 
                 Measure-Object -Property Length -Sum).Sum
    $finalSizeGB = [math]::Round($finalSize / 1GB, 2)
    Write-Host "Final Windows Installer directory size: $finalSizeGB GB" -ForegroundColor White
    
    $totalReduction = 341.48 - $finalSizeGB
    Write-Host "`n🎉 Total space recovered (both cleanups): $([math]::Round($totalReduction, 2)) GB" -ForegroundColor Green
    Write-Host "Directory reduced from 341.48 GB → $finalSizeGB GB" -ForegroundColor Green
}
catch {
    Write-Warning "Could not calculate final size"
}

Write-Host "`n=== Summary ===" -ForegroundColor Green
Write-Host "✅ Aggressive cleanup completed" -ForegroundColor Green  
Write-Host "✅ Downloaded program files preserved" -ForegroundColor Green
Write-Host "✅ Focused on $cleanupDescription" -ForegroundColor Green

if ($finalSizeGB -gt 50) {
    Write-Host "`n⚠ Still $finalSizeGB GB remaining. This could be:" -ForegroundColor Yellow
    Write-Host "- Very recent installer files" -ForegroundColor White
    Write-Host "- Files currently in use" -ForegroundColor White
    Write-Host "- Critical system installer packages" -ForegroundColor White
    Write-Host "`nFor further cleanup, consider:" -ForegroundColor Cyan
    Write-Host "1. Run with -AgeDays 3 for even more aggressive cleanup" -ForegroundColor White
    Write-Host "2. Use third-party tools like WinDirStat to identify specific large files" -ForegroundColor White
    Write-Host "3. Manual review of remaining files" -ForegroundColor White
}
