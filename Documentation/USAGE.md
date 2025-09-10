# Usage Guide - Windows Installer Cleanup Suite

## Overview
This guide provides detailed instructions for using each script in the Windows Installer Cleanup Suite.

## Core Scripts

### Clean-RemoteInstallerHybrid.ps1
**Purpose**: Comprehensive remote cleanup with hybrid UNC/WMI approach

#### Parameters
- `ComputerName` (Mandatory): Target computer name or IP
- `Operation` (Optional): "List", "Clean", or "Size" (Default: "List")
- `FileType` (Optional): "tmp", "msp", "mst", "msi", or "all" (Default: "tmp")
- `OlderThanDays` (Optional): Age threshold in days (Default: 30)
- `WhatIf` (Switch): Preview mode only

#### Examples
```powershell
# List temp files
.\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation List -FileType tmp

# Preview cleanup of MSP files older than 90 days
.\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation Clean -FileType msp -OlderThanDays 90 -WhatIf

# Execute cleanup
.\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation Clean -FileType tmp -OlderThanDays 30
```

### Clean-RemoteInstallerWMI.ps1
**Purpose**: WMI-based remote cleanup

#### Parameters
- `ComputerName` (Mandatory): Target computer name or IP
- `FileType` (Optional): File extension to target (Default: "tmp")
- `OlderThanDays` (Optional): Age threshold in days (Default: 30)
- `WhatIf` (Switch): Preview mode only

#### Examples
```powershell
# Preview temp file cleanup
.\Core\Clean-RemoteInstallerWMI.ps1 -ComputerName "PC001" -FileType tmp -WhatIf

# Clean MSP files older than 60 days
.\Core\Clean-RemoteInstallerWMI.ps1 -ComputerName "PC001" -FileType msp -OlderThanDays 60
```

### Cleanup-RemoteWindowsInstaller.ps1
**Purpose**: Conservative cleanup with comprehensive safety checks

#### Parameters
- `ComputerName` (Optional): Target computer (Default: "LJA-MXL5104133")
- `WhatIf` (Switch): Preview mode only

#### Examples
```powershell
# Preview cleanup
.\Core\Cleanup-RemoteWindowsInstaller.ps1 -ComputerName "PC001" -WhatIf

# Execute cleanup with prompts
.\Core\Cleanup-RemoteWindowsInstaller.ps1 -ComputerName "PC001"
```

## Advanced Scripts

### Cleanup-RemainingInstaller.ps1
**Purpose**: Aggressive cleanup for stubborn issues

#### Parameters
- `ComputerName` (Optional): Target computer (Default: "LJA-MXL5104133")
- `WhatIf` (Switch): Preview mode only
- `AgeDays` (Optional): Age threshold (Default: 15)
- `AnalyzeOnly` (Switch): Analysis only, no cleanup options

#### Cleanup Options
1. Conservative: Files older than specified days
2. Aggressive: Files older than 7 days
3. Very Aggressive: Files older than 3 days
4. Large Files Only: Files >500MB regardless of age
5. Custom: User-specified age threshold

#### Examples
```powershell
# Analyze only
.\Advanced\Cleanup-RemainingInstaller.ps1 -ComputerName "PC001" -AnalyzeOnly

# Preview with 7-day threshold
.\Advanced\Cleanup-RemainingInstaller.ps1 -ComputerName "PC001" -AgeDays 7 -WhatIf

# Interactive cleanup
.\Advanced\Cleanup-RemainingInstaller.ps1 -ComputerName "PC001"
```

### Remote-DiskSpaceCleanup.ps1
**Purpose**: Comprehensive system cleanup and analysis

#### Parameters
- `ComputerName` (Optional): Target computer (prompts if not provided)
- `SkipVerification` (Switch): Skip connectivity tests
- `DryRun` (Switch): Analysis only, no changes

#### Examples
```powershell
# Interactive mode (prompts for computer name)
.\Advanced\Remote-DiskSpaceCleanup.ps1

# Direct computer specification with dry run
.\Advanced\Remote-DiskSpaceCleanup.ps1 -ComputerName "PC001" -DryRun

# Full cleanup with verification
.\Advanced\Remote-DiskSpaceCleanup.ps1 -ComputerName "PC001"
```

## Batch Operations

### Multiple Computer Deployment
```powershell
# Create computer list
$computers = @("PC001", "PC002", "PC003")

# Or from file
$computers = Get-Content "computers.txt"

# Execute across all computers
$results = @()
foreach ($computer in $computers) {
    Write-Host "Processing $computer..." -ForegroundColor Cyan
    try {
        $result = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Clean -FileType tmp -OlderThanDays 30
        $results += [PSCustomObject]@{
            Computer = $computer
            Status = "Success"
            FilesDeleted = $result.FilesDeleted
            SpaceFreedGB = $result.SpaceFreedGB
            Timestamp = Get-Date
        }
    }
    catch {
        $results += [PSCustomObject]@{
            Computer = $computer
            Status = "Failed"
            Error = $_.Exception.Message
            Timestamp = Get-Date
        }
    }
}

# Export results
$results | Export-Csv "cleanup-results-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv" -NoTypeInformation
```

## Safety Guidelines

### Pre-Execution Checklist
1. **Always test first**: Use `-WhatIf` parameter
2. **Verify connectivity**: Ensure remote access works
3. **Check permissions**: Confirm administrative rights
4. **Backup critical data**: If unsure about file importance
5. **Schedule appropriately**: Run during maintenance windows

### Risk Mitigation
- Start with conservative age thresholds (30+ days)
- Begin with temp files only
- Test on non-critical systems first
- Monitor system health post-cleanup
- Keep detailed logs of all operations

### Emergency Procedures
If issues arise after cleanup:
1. Check Windows Event Logs for installer errors
2. Reinstall affected applications if needed
3. Run Windows Update to refresh installer cache
4. Use System File Checker: `sfc /scannow`

## Performance Optimization

### Network Considerations
- Use UNC paths for better performance
- Limit concurrent operations (max 10-20 machines)
- Consider network bandwidth during business hours
- Use local scripts when possible for large deployments

### Memory Management
- Scripts are designed for minimal memory usage
- Monitor performance on resource-constrained systems
- Consider breaking large operations into smaller batches

## Troubleshooting Common Issues

### Access Denied
- Verify administrative privileges
- Check Windows Firewall settings
- Ensure WMI services are running
- Test with alternate credentials

### WMI Connection Failures
- Verify RPC service is running
- Check port 135 accessibility
- Test DCOM configuration
- Validate network connectivity

### Files in Use
- Stop related services if possible
- Schedule cleanup during maintenance windows
- Use safe reboot if necessary
- Skip locked files and retry later

## Monitoring and Reporting

### Built-in Reporting
All scripts provide detailed output including:
- Files processed count
- Space freed in GB
- Error messages and counts
- Execution timestamps
- Before/after disk space metrics

### Custom Reporting
Create custom reports by capturing script output:
```powershell
$output = .\Core\Clean-RemoteInstallerHybrid.ps1 -ComputerName "PC001" -Operation Clean -FileType tmp
$report = [PSCustomObject]@{
    Computer = "PC001"
    FilesDeleted = $output.FilesDeleted
    SpaceFreed = $output.SpaceFreedGB
    ExecutionTime = $output.ExecutionTime
    Status = "Completed"
}
```

## Best Practices

1. **Test thoroughly** in non-production environments
2. **Start conservatively** with longer age thresholds
3. **Monitor results** and adjust parameters as needed
4. **Document changes** for audit purposes
5. **Schedule regular** maintenance using these tools
6. **Keep scripts updated** with latest versions
7. **Train team members** on proper usage procedures
