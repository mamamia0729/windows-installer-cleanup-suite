# WMI-FileOperations.ps1
# Simple WMI-based file operations for remote computers without WinRM

param(
    [Parameter(Mandatory=$true)]
    [string]$ComputerName,
    
    [Parameter(Mandatory=$true)]
    [ValidateSet("List", "Delete", "Count", "Size")]
    [string]$Operation,
    
    [string]$Path = "C:\Windows\Installer\",
    
    [string]$FilePattern = "*.*",
    
    [switch]$Confirm
)

function Get-RemoteFiles {
    param(
        [string]$Computer,
        [string]$DirectoryPath,
        [string]$Pattern
    )
    
    try {
        Write-Host "Connecting to $Computer..." -ForegroundColor Cyan
        
        # Convert pattern to WMI filter
        $wmiPath = $DirectoryPath.Replace("\", "\\")
        if ($wmiPath -notmatch '\\\\$') { $wmiPath += "\\" }
        
        $filter = "Path='$wmiPath'"
        
        if ($Pattern -ne "*.*" -and $Pattern -ne "*") {
            if ($Pattern.StartsWith("*.")) {
                $ext = $Pattern.Substring(2)
                $filter += " AND Extension='$ext'"
            } else {
                $filter += " AND FileName LIKE '$($Pattern.Replace("*", "%"))'"
            }
        }
        
        Write-Host "WMI Filter: $filter" -ForegroundColor Gray
        
        $files = Get-WmiObject -ComputerName $Computer -Class CIM_DataFile -Filter $filter
        return $files
        
    } catch {
        Write-Error "Error accessing remote computer: $($_.Exception.Message)"
        return $null
    }
}

function Invoke-RemoteFileOperation {
    param(
        [string]$Computer,
        [string]$Op,
        [string]$DirectoryPath,
        [string]$Pattern,
        [bool]$ConfirmAction
    )
    
    Write-Host "=== WMI Remote File Operations ===" -ForegroundColor Green
    Write-Host "Computer: $Computer" -ForegroundColor White
    Write-Host "Operation: $Op" -ForegroundColor White
    Write-Host "Path: $DirectoryPath" -ForegroundColor White
    Write-Host "Pattern: $Pattern" -ForegroundColor White
    Write-Host "=" * 50 -ForegroundColor Green
    
    $files = Get-RemoteFiles -Computer $Computer -DirectoryPath $DirectoryPath -Pattern $Pattern
    
    if (-not $files) {
        Write-Host "No files found or unable to access remote computer." -ForegroundColor Yellow
        return
    }
    
    switch ($Op) {
        "List" {
            Write-Host "`nFiles found:" -ForegroundColor Magenta
            $files | ForEach-Object {
                $fileName = Split-Path $_.Name -Leaf
                $sizeMB = [math]::Round($_.FileSize / 1MB, 2)
                $lastMod = [Management.ManagementDateTimeConverter]::ToDateTime($_.LastModified)
                Write-Host "  $fileName ($sizeMB MB) - $($lastMod.ToString('yyyy-MM-dd HH:mm'))"
            }
        }
        
        "Count" {
            Write-Host "`nFile Count: $($files.Count)" -ForegroundColor Green
        }
        
        "Size" {
            $totalSize = ($files | Measure-Object FileSize -Sum).Sum
            Write-Host "`nTotal Files: $($files.Count)" -ForegroundColor Green
            Write-Host "Total Size: $([math]::Round($totalSize / 1MB, 2)) MB" -ForegroundColor Green
            Write-Host "Total Size: $([math]::Round($totalSize / 1GB, 2)) GB" -ForegroundColor Green
        }
        
        "Delete" {
            Write-Host "`nFOUND $($files.Count) FILES TO DELETE" -ForegroundColor Red
            
            if ($ConfirmAction) {
                Write-Host "Files to be deleted:" -ForegroundColor Yellow
                $files | ForEach-Object {
                    $fileName = Split-Path $_.Name -Leaf
                    Write-Host "  $fileName"
                }
                
                $response = Read-Host "`nAre you sure you want to delete these files? (yes/no)"
                if ($response.ToLower() -ne "yes") {
                    Write-Host "Operation cancelled." -ForegroundColor Yellow
                    return
                }
            }
            
            $deleteCount = 0
            $errorCount = 0
            
            foreach ($file in $files) {
                $fileName = Split-Path $file.Name -Leaf
                try {
                    $result = $file.Delete()
                    if ($result.ReturnValue -eq 0) {
                        Write-Host "  ✓ Deleted: $fileName" -ForegroundColor Green
                        $deleteCount++
                    } else {
                        Write-Host "  ✗ Failed to delete: $fileName (Code: $($result.ReturnValue))" -ForegroundColor Red
                        $errorCount++
                    }
                } catch {
                    Write-Host "  ✗ Error deleting: $fileName - $($_.Exception.Message)" -ForegroundColor Red
                    $errorCount++
                }
            }
            
            Write-Host "`nDeletion Summary:" -ForegroundColor Magenta
            Write-Host "  Deleted: $deleteCount files" -ForegroundColor Green
            Write-Host "  Errors: $errorCount files" -ForegroundColor Red
        }
    }
}

# Execute the operation
Invoke-RemoteFileOperation -Computer $ComputerName -Op $Operation -DirectoryPath $Path -Pattern $FilePattern -ConfirmAction $Confirm

Write-Host "`n=== Usage Examples ===" -ForegroundColor Cyan
Write-Host "List all files:" -ForegroundColor Gray
Write-Host "  .\WMI-FileOperations.ps1 -ComputerName LJA-5CD44542Y2 -Operation List" -ForegroundColor Gray
Write-Host "`nCount .tmp files:" -ForegroundColor Gray
Write-Host "  .\WMI-FileOperations.ps1 -ComputerName LJA-5CD44542Y2 -Operation Count -FilePattern '*.tmp'" -ForegroundColor Gray
Write-Host "`nGet size of .msp files:" -ForegroundColor Gray
Write-Host "  .\WMI-FileOperations.ps1 -ComputerName LJA-5CD44542Y2 -Operation Size -FilePattern '*.msp'" -ForegroundColor Gray
Write-Host "`nDelete .tmp files (with confirmation):" -ForegroundColor Gray
Write-Host "  .\WMI-FileOperations.ps1 -ComputerName LJA-5CD44542Y2 -Operation Delete -FilePattern '*.tmp' -Confirm" -ForegroundColor Gray
