# Function to validate computer name/IP
function Test-ComputerNameFormat {
    param([string]$ComputerName)
    
    # Check if it's a valid IP address
    if ([System.Net.IPAddress]::TryParse($ComputerName, [ref]$null)) {
        return $true
    }
    
    # Check if it's a valid hostname (basic validation)
    if ($ComputerName -match '^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?$') {
        return $true
    }
    
    return $false
}

# Function to test connectivity and access
function Test-RemoteAccess {
    param([string]$ComputerName)
    
    Write-Host "Testing connectivity to $ComputerName..." -ForegroundColor Yellow
    
    # Test ping connectivity (PowerShell 5.1 compatible)
    if (-not (Test-Connection -ComputerName $ComputerName -Count 2 -Quiet)) {
        Write-Host "ERROR: Cannot ping $ComputerName" -ForegroundColor Red
        return $false
    }
    
    # Test administrative share access
    $adminShare = "\\$ComputerName\C$"
    if (-not (Test-Path $adminShare)) {
        Write-Host "ERROR: Cannot access administrative share $adminShare" -ForegroundColor Red
        Write-Host "This may be due to:" -ForegroundColor Yellow
        Write-Host "  - Insufficient privileges (need admin rights)" -ForegroundColor Yellow
        Write-Host "  - Windows firewall blocking access" -ForegroundColor Yellow
        Write-Host "  - Administrative shares disabled" -ForegroundColor Yellow
        return $false
    }
    
    Write-Host "[OK] Connectivity and access verified" -ForegroundColor Green
    return $true
}

# Function to get directory size with improved robocopy parsing
function Get-DirectorySize {
    param([string]$Path)
    
    try {
        $output = robocopy $Path "NULL" /L /XJ /R:0 /W:0 /NP /NDL /NC /BYTES /S 2>$null
        $bytesLine = $output | Select-String "Bytes :" | Select-Object -Last 1
        
        if ($bytesLine) {
            # More robust regex to extract bytes (PowerShell 5.1 compatible)
            if ($bytesLine.Line -match 'Bytes\s*:\s*([\d,]+)') {
                $bytesStr = $matches[1] -replace ',', ''
                return [long]$bytesStr
            }
        }
        
        # Fallback: try different parsing approach
        $totalLine = $output | Select-String "Total.*Bytes" | Select-Object -Last 1
        if ($totalLine) {
            $numbers = [regex]::Matches($totalLine.Line, '([\d,]+)')
            if ($numbers.Count -gt 0) {
                $lastNumber = $numbers[-1].Groups[1].Value -replace ',', ''
                return [long]$lastNumber
            }
        }
        
        return 0
    } catch {
        Write-Host "    Error calculating size: $($_.Exception.Message)" -ForegroundColor Red
        return 0
    }
}

# Main script starts here
Clear-Host
Write-Host "=== Windows Directory Size Analyzer ===" -ForegroundColor Cyan
Write-Host "This script analyzes Windows directory sizes on local or remote computers." -ForegroundColor Gray
Write-Host ""

# Get and validate computer input
do {
    $computer = Read-Host "Enter the computer name or IP to analyze (or 'localhost' for local)"
    
    if ([string]::IsNullOrWhiteSpace($computer)) {
        Write-Host "ERROR: Computer name cannot be empty" -ForegroundColor Red
        continue
    }
    
    # Handle localhost/local computer
    if ($computer -eq "localhost" -or $computer -eq "." -or $computer -eq $env:COMPUTERNAME) {
        $isLocal = $true
        $computer = $env:COMPUTERNAME
        Write-Host "Analyzing local computer: $computer" -ForegroundColor Green
        break
    }
    
    if (-not (Test-ComputerNameFormat $computer)) {
        Write-Host "ERROR: Invalid computer name or IP format" -ForegroundColor Red
        continue
    }
    
    $isLocal = $false
    break
    
} while ($true)

Write-Host "=== Windows Directory Analysis for $computer ===" -ForegroundColor Cyan
Write-Host ""

# Test connectivity for remote computers
if (-not $isLocal) {
    if (-not (Test-RemoteAccess $computer)) {
        Write-Host "Cannot proceed with analysis. Exiting." -ForegroundColor Red
        exit 1
    }
    Write-Host ""
}

$windowsDirs = @("System32", "SysWOW64", "Temp", "Logs", "SoftwareDistribution", "WinSxS", "Installer", "Microsoft.NET", "assembly", "Prefetch")
$results = @()
$installerAnalysis = $null
$currentDir = 0
$totalDirs = $windowsDirs.Count

foreach ($dir in $windowsDirs) {
    $currentDir++
    
    # Determine path based on local vs remote
    if ($isLocal) {
        $path = "C:\Windows\$dir"
    } else {
        $path = "\\$computer\C$\Windows\$dir"
    }
    
    Write-Host "[$currentDir/$totalDirs] Analyzing Windows\$dir..." -ForegroundColor Yellow
    
    if (Test-Path $path) {
        try {
            $bytes = Get-DirectorySize $path
            
            if ($bytes -gt 0) {
                $sizeGB = [math]::Round($bytes / 1GB, 2)
                $results += New-Object PSObject -Property @{
                    Directory = "Windows\$dir"
                    SizeGB = $sizeGB
                    Bytes = $bytes
                }
                Write-Host "    Size: $sizeGB GB" -ForegroundColor Green
            } else {
                Write-Host "    Could not determine size" -ForegroundColor Yellow
            }
            
            # Enhanced Installer directory analysis (store data for later display)
            if ($dir -eq "Installer") {
                try {
                    $files = Get-ChildItem -Path $path -File -ErrorAction SilentlyContinue
                    
                    if ($files.Count -gt 0) {
                        # File type analysis
                        $msiFiles = $files | Where-Object { $_.Extension -eq ".msi" }
                        $mspFiles = $files | Where-Object { $_.Extension -eq ".msp" }
                        $otherFiles = $files | Where-Object { $_.Extension -notin @(".msi", ".msp") }
                        
                        $msiSizeGB = if ($msiFiles.Count -gt 0) { [math]::Round((($msiFiles | Measure-Object Length -Sum).Sum/1GB), 2) } else { 0 }
                        $mspSizeGB = if ($mspFiles.Count -gt 0) { [math]::Round((($mspFiles | Measure-Object Length -Sum).Sum/1GB), 2) } else { 0 }
                        
                        # Store installer analysis data for later display
                        $installerAnalysis = New-Object PSObject -Property @{
                            TotalFiles = $files.Count
                            MsiCount = $msiFiles.Count
                            MspCount = $mspFiles.Count
                            OtherCount = $otherFiles.Count
                            MsiSizeGB = $msiSizeGB
                            MspSizeGB = $mspSizeGB
                            MspFiles = $mspFiles
                        }
                        
                        # Only prompt for cleanup if MSP files exist
                        if ($mspFiles.Count -gt 0) {
                            Write-Host ""
                            Write-Host "    WARNING: Found $($mspFiles.Count) MSP patch files ($mspSizeGB GB)" -ForegroundColor Yellow
                            Write-Host "    MSP files can usually be safely deleted after patches are installed." -ForegroundColor Yellow
                            Write-Host ""
                            
                            do {
                                $cleanup = Read-Host "    Delete ALL $($mspFiles.Count) .msp files? (Y/N/Details)"
                                $cleanup = $cleanup.ToUpper()
                                
                                if ($cleanup -eq "DETAILS" -or $cleanup -eq "D") {
                                    Write-Host ""
                                    Write-Host "    MSP files found:" -ForegroundColor Gray
                                    $topMspFiles = $mspFiles | Sort-Object Length -Descending | Select-Object -First 5
                                    foreach ($file in $topMspFiles) {
                                        $sizeMB = [math]::Round($file.Length/1MB, 2)
                                        Write-Host "      $($file.Name) - $sizeMB MB" -ForegroundColor Gray
                                    }
                                    if ($mspFiles.Count -gt 5) {
                                        Write-Host "      ... and $($mspFiles.Count - 5) more files" -ForegroundColor Gray
                                    }
                                    Write-Host ""
                                    continue
                                }
                                
                                if ($cleanup -eq "Y") {
                                    Write-Host "    Deleting .msp files..." -ForegroundColor Red
                                    $deletedCount = 0
                                    $failedCount = 0
                                    
                                    foreach ($file in $mspFiles) {
                                        try {
                                            Remove-Item $file.FullName -Force -ErrorAction Stop
                                            $deletedCount++
                                            if ($deletedCount % 10 -eq 0) {
                                                Write-Host "    Progress: $deletedCount/$($mspFiles.Count) files deleted" -ForegroundColor DarkRed
                                            }
                                        } catch {
                                            $failedCount++
                                            Write-Host "    Failed to delete: $($file.Name) - $($_.Exception.Message)" -ForegroundColor Yellow
                                        }
                                    }
                                    
                                    Write-Host ""
                                    Write-Host "    Cleanup Summary:" -ForegroundColor Green
                                    Write-Host "      Successfully deleted: $deletedCount files" -ForegroundColor Green
                                    if ($failedCount -gt 0) {
                                        Write-Host "      Failed to delete: $failedCount files" -ForegroundColor Yellow
                                    }
                                    $spaceFreed = [math]::Round($mspSizeGB * ($deletedCount / $mspFiles.Count), 2)
                                    Write-Host "      Estimated space freed: $spaceFreed GB" -ForegroundColor Green
                                    
                                    # Update installer analysis after cleanup
                                    $installerAnalysis.MspCount = $mspFiles.Count - $deletedCount
                                    $installerAnalysis.MspSizeGB = [math]::Round($mspSizeGB - $spaceFreed, 2)
                                    break
                                } elseif ($cleanup -eq "N") {
                                    Write-Host "    No files were deleted." -ForegroundColor Yellow
                                    break
                                } else {
                                    Write-Host "    Please enter Y (Yes), N (No), or Details" -ForegroundColor Red
                                }
                            } while ($true)
                        }
                    } else {
                        # No files found - create empty analysis object
                        $installerAnalysis = New-Object PSObject -Property @{
                            TotalFiles = 0
                            MsiCount = 0
                            MspCount = 0
                            OtherCount = 0
                            MsiSizeGB = 0
                            MspSizeGB = 0
                            MspFiles = @()
                        }
                    }
                } catch {
                    Write-Host "    Error analyzing Installer directory details: $($_.Exception.Message)" -ForegroundColor Red
                    # Create error analysis object
                    $installerAnalysis = New-Object PSObject -Property @{
                        TotalFiles = "Error"
                        MsiCount = "Error"
                        MspCount = "Error"
                        OtherCount = "Error"
                        MsiSizeGB = 0
                        MspSizeGB = 0
                        MspFiles = @()
                    }
                }
            }
        } catch {
            Write-Host "    Error analyzing Windows\$dir - $($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host "    Windows\$dir not found or inaccessible" -ForegroundColor Gray
    }
    
    # Add small delay for better user experience
    Start-Sleep -Milliseconds 100
}

Write-Host ""
Write-Host "=== RESULTS (Sorted by Size) ===" -ForegroundColor Green
$sortedResults = $results | Sort-Object SizeGB -Descending
foreach ($result in $sortedResults) {
    if ($result.SizeGB -gt 10) { 
        $color = "Red" 
    } elseif ($result.SizeGB -gt 5) { 
        $color = "Yellow" 
    } else { 
        $color = "White" 
    }
    Write-Host "$($result.Directory): $($result.SizeGB) GB" -ForegroundColor $color
}

$totalSize = ($results | Measure-Object SizeGB -Sum).Sum
Write-Host ""
Write-Host "Total Windows subdirectories analyzed: $([math]::Round($totalSize, 2)) GB" -ForegroundColor Cyan

# Display Windows Installer Directory Analysis in RESULTS
if ($installerAnalysis -ne $null) {
    Write-Host ""
    Write-Host "=== WINDOWS INSTALLER DIRECTORY ANALYSIS ===" -ForegroundColor Cyan
    Write-Host "Total files: $($installerAnalysis.TotalFiles)"
    Write-Host "MSI files: $($installerAnalysis.MsiCount)" -ForegroundColor White
    $mspColor = if ($installerAnalysis.MspCount -gt 0) { "Yellow" } else { "White" }
    Write-Host "MSP files: $($installerAnalysis.MspCount)" -ForegroundColor $mspColor
    Write-Host "Other files: $($installerAnalysis.OtherCount)"
    
    if ($installerAnalysis.MsiSizeGB -gt 0) {
        Write-Host "Total MSI size: $($installerAnalysis.MsiSizeGB) GB" -ForegroundColor White
    }
    
    if ($installerAnalysis.MspSizeGB -gt 0) {
        Write-Host "Total MSP size: $($installerAnalysis.MspSizeGB) GB" -ForegroundColor Yellow
    } else {
        Write-Host "No MSP files found" -ForegroundColor Green
    }
}
