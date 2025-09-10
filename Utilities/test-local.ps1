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
    
    # Test ping connectivity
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
    
    Write-Host "✓ Connectivity and access verified" -ForegroundColor Green
    return $true
}

# Function to get directory size with improved robocopy parsing
function Get-DirectorySize {
    param([string]$Path)
    
    try {
        $output = robocopy $Path "NULL" /L /XJ /R:0 /W:0 /NP /NDL /NC /BYTES /S 2>$null
        $bytesLine = $output | Select-String "Bytes :" | Select-Object -Last 1
        
        if ($bytesLine) {
            # More robust regex to extract bytes
            $match = [regex]::Match($bytesLine.Line, 'Bytes\s*:\s*([\d,]+)')
            if ($match.Success) {
                $bytesStr = $match.Groups[1].Value -replace ',', ''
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
Write-Host "=== Windows Directory Size Analyzer (Test Version) ===" -ForegroundColor Cyan
Write-Host "Testing with localhost..." -ForegroundColor Gray
Write-Host ""

# Hardcode localhost for testing
$computer = "localhost"
$isLocal = $true
$computer = $env:COMPUTERNAME
Write-Host "Analyzing local computer: $computer" -ForegroundColor Green

Write-Host "=== Windows Directory Analysis for $computer ===" -ForegroundColor Cyan
Write-Host ""

$windowsDirs = @("System32", "SysWOW64", "Temp", "Logs", "SoftwareDistribution", "WinSxS", "Installer", "Microsoft.NET", "assembly", "Prefetch")
$results = @()
$currentDir = 0
$totalDirs = $windowsDirs.Count

foreach ($dir in $windowsDirs) {
    $currentDir++
    
    # Use local path
    $path = "C:\Windows\$dir"
    
    Write-Host "[$currentDir/$totalDirs] Analyzing Windows\$dir..." -ForegroundColor Yellow
    
    if (Test-Path $path) {
        try {
            $bytes = Get-DirectorySize $path
            
            if ($bytes -gt 0) {
                $sizeGB = [math]::Round($bytes / 1GB, 2)
                $results += [PSCustomObject]@{
                    Directory = "Windows\$dir"
                    SizeGB = $sizeGB
                    Bytes = $bytes
                }
                Write-Host "    Size: $sizeGB GB" -ForegroundColor Green
            } else {
                Write-Host "    Could not determine size" -ForegroundColor Yellow
            }
        } catch {
            Write-Host "    Error analyzing Windows\$dir`: $($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host "    Windows\$dir not found or inaccessible" -ForegroundColor Gray
    }
    
    # Add small delay for better user experience
    Start-Sleep -Milliseconds 100
}

Write-Host ""
Write-Host "=== RESULTS (Sorted by Size) ===" -ForegroundColor Green
$results | Sort-Object SizeGB -Descending | ForEach-Object {
    $color = if ($_.SizeGB -gt 10) { "Red" } elseif ($_.SizeGB -gt 5) { "Yellow" } else { "White" }
    Write-Host "$($_.Directory): $($_.SizeGB) GB" -ForegroundColor $color
}

$totalSize = ($results | Measure-Object SizeGB -Sum).Sum
Write-Host ""
Write-Host "Total Windows subdirectories analyzed: $([math]::Round($totalSize, 2)) GB" -ForegroundColor Cyan
