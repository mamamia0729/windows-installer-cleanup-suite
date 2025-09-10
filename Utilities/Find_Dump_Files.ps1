# Dump File Finder Script
# This script locates and analyzes all dump files on the system

# Start timing execution
$startTime = Get-Date
Write-Host "Starting dump file search at $startTime" -ForegroundColor Cyan

# Define common dump file extensions
$dumpExtensions = @("*.dmp", "*.mdmp", "*.hdmp", "*.kdmp", "*.dump", "*.core")

# Create results directory if it doesn't exist
$resultsDir = "$PSScriptRoot\DumpFileAnalysis"
if (-not (Test-Path -Path $resultsDir)) {
    New-Item -Path $resultsDir -ItemType Directory | Out-Null
    Write-Host "Created results directory: $resultsDir" -ForegroundColor Green
}

# Initialize counters and arrays
$totalFiles = 0
$totalSize = 0
$dumpFiles = @()

# Function to get readable file size
function Get-ReadableSize {
    param([long]$Size)
    
    if ($Size -ge 1GB) { 
        return "{0:N2} GB" -f ($Size / 1GB) 
    }
    elseif ($Size -ge 1MB) { 
        return "{0:N2} MB" -f ($Size / 1MB) 
    }
    elseif ($Size -ge 1KB) { 
        return "{0:N2} KB" -f ($Size / 1KB) 
    }
    else { 
        return "$Size Bytes" 
    }
}

# Function to search a drive for dump files
function Search-DriveForDumpFiles {
    param([string]$DriveLetter)
    
    Write-Host "`nSearching $DriveLetter`: drive for dump files..." -ForegroundColor Yellow
    
    foreach ($ext in $dumpExtensions) {
        try {
            Write-Host "  Looking for $ext files..." -ForegroundColor DarkGray
            
            # Use Get-ChildItem to find dump files
            $files = Get-ChildItem -Path "$DriveLetter`:\*" -Include $ext -Recurse -ErrorAction SilentlyContinue -File
            
            if ($files.Count -gt 0) {
                Write-Host "  Found $($files.Count) $ext files" -ForegroundColor Green
                $script:totalFiles += $files.Count
                $script:dumpFiles += $files
                $extSize = ($files | Measure-Object -Property Length -Sum).Sum
                $script:totalSize += $extSize
                Write-Host "  Size: $(Get-ReadableSize -Size $extSize)" -ForegroundColor Green
            }
            else {
                Write-Host "  No $ext files found" -ForegroundColor DarkGray
            }
        }
        catch {
            Write-Host "  Error searching for $ext $_" -ForegroundColor Red
        }
    }
}

# Get all available drives
$drives = Get-PSDrive -PSProvider FileSystem

# Search each drive
foreach ($drive in $drives) {
    Search-DriveForDumpFiles -DriveLetter $drive.Name
}

# Process the results
if ($dumpFiles.Count -gt 0) {
    # Export full details to CSV
    $csvPath = "$resultsDir\DumpFiles_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
    $dumpFiles | Select-Object FullName, 
                             @{Name="Size"; Expression={Get-ReadableSize -Size $_.Length}}, 
                             @{Name="SizeBytes"; Expression={$_.Length}},
                             LastWriteTime, 
                             CreationTime | 
                 Export-Csv -Path $csvPath -NoTypeInformation
    
    Write-Host "`nExported detailed results to: $csvPath" -ForegroundColor Green
    
    # Generate summary by location
    $locationSummary = $dumpFiles | 
                        Group-Object -Property {Split-Path -Parent $_.FullName} | 
                        Select-Object @{Name="Location"; Expression={$_.Name}}, 
                                     @{Name="FileCount"; Expression={$_.Count}}, 
                                     @{Name="TotalSize"; Expression={Get-ReadableSize -Size ($_.Group | Measure-Object -Property Length -Sum).Sum}}
    
    $summaryPath = "$resultsDir\DumpFilesSummary_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
    $locationSummary | Export-Csv -Path $summaryPath -NoTypeInformation
    
    Write-Host "Exported location summary to: $summaryPath" -ForegroundColor Green
    
    # Generate summary by age
    $ageSummary = $dumpFiles | 
                   Group-Object -Property {
                       $age = (Get-Date) - $_.LastWriteTime
                       if ($age.Days -lt 7) { "Less than 1 week" }
                       elseif ($age.Days -lt 30) { "1-4 weeks" }
                       elseif ($age.Days -lt 90) { "1-3 months" }
                       elseif ($age.Days -lt 365) { "3-12 months" }
                       else { "More than 1 year" }
                   } | 
                   Select-Object @{Name="Age"; Expression={$_.Name}}, 
                                @{Name="FileCount"; Expression={$_.Count}}, 
                                @{Name="TotalSize"; Expression={Get-ReadableSize -Size ($_.Group | Measure-Object -Property Length -Sum).Sum}}
    
    $ageSummaryPath = "$resultsDir\DumpFilesAgeSummary_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
    $ageSummary | Export-Csv -Path $ageSummaryPath -NoTypeInformation
    
    Write-Host "Exported age summary to: $ageSummaryPath" -ForegroundColor Green
    
    # Display the top 10 largest files
    Write-Host "`nTop 10 Largest Dump Files:" -ForegroundColor Cyan
    $dumpFiles | 
        Sort-Object -Property Length -Descending | 
        Select-Object -First 10 | 
        Format-Table -Property FullName, 
                              @{Name="Size"; Expression={Get-ReadableSize -Size $_.Length}}, 
                              LastWriteTime -AutoSize
}

# Calculate and display total execution time
$endTime = Get-Date
$executionTime = ($endTime - $startTime)

Write-Host "`nSummary:" -ForegroundColor Cyan
Write-Host "=======================================" -ForegroundColor Cyan
Write-Host "Total dump files found: $totalFiles"
Write-Host "Total size: $(Get-ReadableSize -Size $totalSize)"
Write-Host "Execution time: $($executionTime.Minutes) minutes, $($executionTime.Seconds) seconds"
Write-Host "Results saved to: $resultsDir"
Write-Host "=======================================" -ForegroundColor Cyan