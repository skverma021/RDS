<#!
.SYNOPSIS
  Configures RDS settings and applies appropriate GPOs based on server OS and OU structure.

.DESCRIPTION
  This script:
  1. Checks the operating system version
  2. Determines the OU where the server is located via ADSI
  3. Applies appropriate GPO based on OU hierarchy (Windows/MSG)
  4. Adds computer to security group
  5. Installs RDS role if not present with specific Event Logging
  6. Forces GPO update and reboots server

.NOTES
  File Name      : RDS_Configuration.ps1
  Author         : Sunil Kumar
  Version        : 2.3
  Creation Date  : (auto)
  Purpose        : Automated RDS configuration for Windows servers with RDS-specific Event Logging

  Requirements:
  - Administrative privileges
  - Access to Active Directory via ADSI
  - Network connectivity to domain controller

.PARAMETER LogPath
  Path for the log file. Default is C:\IPE\Logs\RDS_configuration.log

.EXAMPLE
  .\RDS_Configuration.ps1
  Runs the script with default log path

.EXAMPLE
  .\RDS_Configuration.ps1 -LogPath "C:\Custom\Logs\config.log"
  Runs the script with custom log path
#>

[CmdletBinding()]
param(
  [string]$LogPath = "C:\IPE\Logs\RDS_configuration.log"
)

# Event Log Constants for RDS
$EventLogSource = "RDS Configuration Script"
$EventLogName = "Application"

# Function to write logs and create log file if not exists
function Write-Log {
  param(
      [Parameter(Mandatory=$true)]
      [string]$Message,

      [Parameter(Mandatory=$false)]
      [ValidateSet("INFO","WARN","ERROR","SUCCESS")]
      [string]$Level = "INFO"
  )

  # Create log directory and file if they don't exist
  $logDir = Split-Path $LogPath -Parent
  if (-not (Test-Path $logDir)) {
      New-Item -ItemType Directory -Path $logDir -Force | Out-Null
      Write-Host "Created log directory: $logDir" -ForegroundColor Yellow
  }

  if (-not (Test-Path $LogPath)) {
      New-Item -ItemType File -Path $LogPath -Force | Out-Null
      Write-Host "Created log file: $LogPath" -ForegroundColor Yellow
  }

  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  $logMessage = "$timestamp [$Level] - $Message"

  # Write to log file
  Add-Content -Path $LogPath -Value $logMessage -Force

  # Also write to console with colors
  switch($Level) {
      "INFO"    { Write-Host $logMessage -ForegroundColor Gray }
      "WARN"    { Write-Host $logMessage -ForegroundColor Yellow }
      "ERROR"   { Write-Host $logMessage -ForegroundColor Red }
      "SUCCESS" { Write-Host $logMessage -ForegroundColor Green }
  }
}

# Function to create Event Log Source if not exists (for RDS logging only)
function Initialize-RDSEventLogSource {
  try {
      if (-not [System.Diagnostics.EventLog]::SourceExists($EventLogSource)) {
          Write-Log "Creating Event Log Source for RDS logging: $EventLogSource" "INFO"
          [System.Diagnostics.EventLog]::CreateEventSource($EventLogSource, $EventLogName)
          Write-Log "Event Log Source created successfully for RDS logging" "SUCCESS"
      }
      return $true
  }
  catch {
      Write-Log "Failed to create Event Log Source for RDS logging: $_" "WARN"
      return $false
  }
}

# Function to write Event Log for RDS operations only
function Write-RDSEventLog {
  param(
      [Parameter(Mandatory=$true)]
      [string]$Message,

      [Parameter(Mandatory=$true)]
      [ValidateSet("Information", "Warning", "Error")]
      [string]$EntryType,

      [Parameter(Mandatory=$true)]
      [ValidateSet(6000, 6001, 6002)]
      [int]$EventID
  )

  try {
      # Write to Event Log only for RDS events
      Write-EventLog -LogName $EventLogName -Source $EventLogSource `
          -EventId $EventID -EntryType $EntryType -Message $Message -Category 0
      Write-Log "RDS Event Log written: ID $EventID, Type $EntryType" "INFO"
      return $true
  }
  catch {
      Write-Log "Failed to write RDS Event Log: $_" "WARN"
      return $false
  }
}

# Function to get OS version
function Get-OSVersion {
  try {
      $os = Get-WmiObject Win32_OperatingSystem
      $caption = $os.Caption

      Write-Log "Operating System: $caption" "INFO"

      # Determine OS version for OU mapping
      if ($caption -like "*2022*") { return "2022" }
      elseif ($caption -like "*2025*") { return "2025" }
      elseif ($caption -like "*2019*") { return "2019" }
      elseif ($caption -like "*2016*") { return "2016" }
      elseif ($caption -like "*2012 R2*") { return "2012R2" }
      else {
          Write-Log "Unsupported OS version detected: $caption" "ERROR"
          throw "Unsupported OS version"
      }
  }
  catch {
      Write-Log "Failed to get OS version: $_" "ERROR"
      throw
  }
}

# Function to get computer OU details via ADSI
function Get-ComputerOUDetails {
  try {
      # Get current computer name
      $computerName = $env:COMPUTERNAME

      # Create ADSI searcher for computer object
      $root = [ADSI]"LDAP://RootDSE"
      $domainDN = $root.defaultNamingContext

      $searcher = New-Object DirectoryServices.DirectorySearcher
      $searcher.SearchRoot = [ADSI]"LDAP://$domainDN"
      $searcher.Filter = "(&(objectCategory=computer)(name=$computerName))"
      $searcher.SearchScope = "Subtree"

      $result = $searcher.FindOne()

      if ($null -eq $result) {
          Write-Log "Computer object not found in Active Directory" "ERROR"
          throw "Computer object not found"
      }

      $computerDN = $result.Properties["distinguishedName"][0]
      Write-Log "Computer DN: $computerDN" "INFO"

      # Extract OU path (remove computer CN from DN)
      $ouPath = $computerDN -replace "^CN=$computerName,", ""

      # Check if path contains MSG
      $isMSG = $ouPath -like "*MSG*"

      # Extract the specific OU level (2022, 2019, etc.)
      $ouLevel = ""
      $ouParts = $ouPath -split ","
      foreach ($part in $ouParts) {
          if ($part -like "OU=2022*" -or $part -like "OU=2019*" -or `
              $part -like "OU=2016*" -or $part -like "OU=2012R2*" -or `
              $part -like "OU=2025*") {
              $ouLevel = ($part -replace "OU=", "").Split(",")[0]
              break
          }
      }

      if ([string]::IsNullOrEmpty($ouLevel)) {
          Write-Log "Could not determine OS level OU from path: $ouPath" "ERROR"
          throw "OS level OU not found"
      }

      return @{
          OUPath = $ouPath
          IsMSG = $isMSG
          OULevel = $ouLevel
          DistinguishedName = $computerDN
      }
  }
  catch {
      Write-Log "Failed to get computer OU details: $_" "ERROR"
      throw
  }
}

# Function to apply GPO to OU via ADSI
function Apply-GPOToOU {
  param(
      [string]$OUPath,
      [string]$GPOName,
      [string]$OULevel
  )

  try {
      Write-Log "Attempting to apply GPO '$GPOName' to OU: $OUPath" "INFO"

      # Locate the GPO's container in AD to get its distinguishedName
      $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetCurrentDomain()
      $domainDN = $domain.GetDirectoryEntry().distinguishedName

      $searcher = New-Object DirectoryServices.DirectorySearcher
      $searcher.SearchRoot = [ADSI]"LDAP://CN=Policies,CN=System,$domainDN"
      $searcher.Filter = "(&(objectCategory=groupPolicyContainer)(displayName=$GPOName))"

      $gpoResult = $searcher.FindOne()
      if ($gpoResult -eq $null) {
          Write-Log "GPO '$GPOName' not found in domain" "ERROR"
          throw "GPO not found"
      }

      $gpoDN = [string]$gpoResult.Properties["distinguishedName"][0]
      Write-Log "Found GPO DN: $gpoDN" "INFO"

      # Load the OU and read its current gPLink attribute
      $ouEntry = [ADSI]"LDAP://$OUPath"
      $ouEntry.RefreshCache(@("gPLink"))
      $existingLink = [string]$ouEntry.Properties["gPLink"].Value

      # gPLink stores entries as [LDAP://<GPO DN>;<options>][LDAP://...;...]...
      # Parse existing entries to check whether this GPO is already linked.
      $isLinked = $false
      if ($existingLink) {
          foreach ($entryMatch in [regex]::Matches($existingLink, '\[LDAP://([^;]+);(\d+)\]')) {
              if ($entryMatch.Groups[1].Value -ieq $gpoDN) {
                  $isLinked = $true
                  break
              }
          }
      }

      if ($isLinked) {
          Write-Log "GPO already linked." "INFO"
          return $true
      }

      # Not linked yet -- write the link directly via ADSI (no GroupPolicy
      # module, per this script's ADSI-only design).
      #
      # Link option 0 = enabled, not enforced.
      #
      # New entries are APPENDED, which gives the new link the LOWEST
      # precedence (Windows applies the LAST entry in gPLink first / with
      # lowest priority -- the entry order in gPLink is the reverse of the
      # "Link Order" column shown in GPMC). This is the safer default for an
      # automated linker: it won't silently override any GPO already linked
      # at this OU. To force highest precedence instead, prepend the new
      # entry ("$newEntry$existingLink") rather than appending.
      $linkOption = 0
      $newEntry = "[LDAP://$gpoDN;$linkOption]"
      $updatedLink = if ($existingLink) { "$existingLink$newEntry" } else { $newEntry }

      $ouEntry.Put("gPLink", $updatedLink)
      $ouEntry.SetInfo()

      Write-Log "GPO '$GPOName' linked to OU '$OUPath'" "SUCCESS"
      return $true
  }
  catch {
      Write-Log "Failed to apply GPO: $_" "ERROR"
      return $false
  }
}

# Function to add computer to security group
function Add-ComputerToGroup {
  param(
      [string]$GroupName,
      [string]$ComputerDN
  )

  try {
      Write-Log "Attempting to add computer to group: $GroupName" "INFO"

      # Search for the group
      $root = [ADSI]"LDAP://RootDSE"
      $domainDN = $root.defaultNamingContext

      $searcher = New-Object DirectoryServices.DirectorySearcher
      $searcher.SearchRoot = [ADSI]"LDAP://$domainDN"
      $searcher.Filter = "(&(objectCategory=group)(name=$GroupName))"

      $groupResult = $searcher.FindOne()

      if ($groupResult -eq $null) {
          Write-Log "Security group '$GroupName' not found" "ERROR"
          return $false
      }

      $groupDN = $groupResult.Properties["distinguishedName"][0]
      $group = [ADSI]"LDAP://$groupDN"

      # Check if computer is already member
      $members = $group.Member
      $isMember = $false

      foreach ($member in $members) {
          if ($member -eq $ComputerDN) {
              $isMember = $true
              break
          }
      }

      if ($isMember) {
          Write-Log "Computer is already member of group '$GroupName'" "INFO"
          return $true
      }

      # Add computer to group
      $group.Member.Add($ComputerDN)
      $group.SetInfo()

      Write-Log "Successfully added computer to group: $GroupName" "SUCCESS"
      return $true
  }
  catch {
      Write-Log "Failed to add computer to group: $_" "ERROR"
      return $false
  }
}

# Function to check and install RDS role with specific Event Logging
function Install-RDSRole {
  try {
      Write-Log "Checking RDS Remote Desktop Session Host role..." "INFO"

      # Initialize Event Log source for RDS
      $eventLogReady = Initialize-RDSEventLogSource

      # Check if RDS role is installed
      $feature = Get-WindowsFeature -Name RDS-RD-Server -ErrorAction SilentlyContinue

      if ($feature.Installed) {
          Write-Log "RDS Remote Desktop Session Host role is already installed" "INFO"

          # Event ID 6001: RDS Role Already Installed
          if ($eventLogReady) {
              $eventMessage = "RDS Remote Desktop Session Host role is already installed on $env:COMPUTERNAME"
              Write-RDSEventLog -Message $eventMessage -EntryType "Information" -EventID 6001
          }
          return $true
      }

      Write-Log "RDS Remote Desktop Session Host role is not installed. Beginning installation..." "INFO"

      # Event ID 6000: RDS Role Installation Started
      if ($eventLogReady) {
          $startMessage = "Starting RDS Remote Desktop Session Host role installation on $env:COMPUTERNAME"
          Write-RDSEventLog -Message $startMessage -EntryType "Information" -EventID 6000
      }

      # Install the role
      $installResult = Install-WindowsFeature -Name RDS-RD-Server -IncludeManagementTools -Restart:$false

      if ($installResult.Success) {
          $successMessage = "RDS Remote Desktop Session Host role installed successfully on $env:COMPUTERNAME"
          Write-Log $successMessage "SUCCESS"

          # Event ID 6000: RDS Role Installation Success
          if ($eventLogReady) {
              $detailedMessage = @"
RDS Role Installation Successful
Computer: $env:COMPUTERNAME
Installed Features: $($installResult.FeatureResult.Count)
Restart Required: $($installResult.RestartNeeded)
Exit Code: $($installResult.ExitCode)
"@
              Write-RDSEventLog -Message $detailedMessage -EntryType "Information" -EventID 6000
          }

          # Log detailed feature installation results to file
          foreach ($featureResult in $installResult.FeatureResult) {
              Write-Log "Installed feature: $($featureResult.Name) - $($featureResult.ExitCode)" "INFO"
          }
          return $true
      }
      else {
          $errorMessage = "Failed to install RDS role on $env:COMPUTERNAME. Exit code: $($installResult.ExitCode)"
          Write-Log $errorMessage "ERROR"

          # Event ID 6002: RDS Role Installation Failed
          if ($eventLogReady) {
              $failureMessage = @"
RDS Role Installation Failed
Computer: $env:COMPUTERNAME
Exit Code: $($installResult.ExitCode)
Error: $($installResult.Error)
"@
              Write-RDSEventLog -Message $failureMessage -EntryType "Error" -EventID 6002
          }

          # Log detailed failure information to file
          if ($installResult.FeatureResult -ne $null) {
              foreach ($featureResult in $installResult.FeatureResult) {
                  if ($featureResult.ExitCode -ne 0) {
                      Write-Log "Failed feature: $($featureResult.Name) - Error: $($featureResult.Message)" "ERROR"
                  }
              }
          }
          return $false
      }
  }
  catch [System.Exception] {
      $errorMessage = "Error installing RDS role on $env:COMPUTERNAME: $_"
      Write-Log $errorMessage "ERROR"

      # Event ID 6002: RDS Role Installation Failed with exception
      if ($eventLogReady) {
          $exceptionMessage = @"
RDS Role Installation Failed with Exception
Computer: $env:COMPUTERNAME
Exception: $($_.Exception.GetType().FullName)
Message: $($_.Exception.Message)
"@
          Write-RDSEventLog -Message $exceptionMessage -EntryType "Error" -EventID 6002
      }

      # Log specific error details to file
      Write-Log "Exception Type: $($_.Exception.GetType().FullName)" "ERROR"
      if ($_.Exception.InnerException -ne $null) {
          Write-Log "Inner Exception: $($_.Exception.InnerException.Message)" "ERROR"
      }
      return $false
  }
  catch {
      $errorMessage = "Unexpected error installing RDS role on $env:COMPUTERNAME: $_"
      Write-Log $errorMessage "ERROR"

      # Event ID 6002: RDS Role Installation Failed with unexpected error
      if ($eventLogReady) {
          Write-RDSEventLog -Message $errorMessage -EntryType "Error" -EventID 6002
      }
      return $false
  }
}

# Function to force GPO update
function Invoke-GPUpdate {
  try {
      Write-Log "Forcing GPO update..." "INFO"

      # Force GPUpdate
      $result = gpupdate /force

      Write-Log "GPO update completed: $result" "SUCCESS"
      return $true
  }
  catch {
      Write-Log "Error during GPUpdate: $_" "ERROR"
      return $false
  }
}

# Main script execution
function Main {
  Write-Log "========== RDS Configuration Script Started ==========" "INFO"
  Write-Log "Script Version: 2.3 | Author: Sunil Kumar" "INFO"
  Write-Log "Log file: $LogPath" "INFO"

  # Run-as info (who runs this script)
  $wi = [Security.Principal.WindowsIdentity]::GetCurrent()
  $wp = New-Object Security.Principal.WindowsPrincipal($wi)
  $runAs = $wi.Name
  $isElevated = $wp.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  Write-Log "Executing as: $runAs | Elevated: $isElevated" "INFO"

  # Verify log file exists or create it
  if (-not (Test-Path $LogPath)) {
      Write-Log "Log file will be created automatically when first log entry is written" "INFO"
  }

  try {
      # Step 1: Get OS version
      Write-Log "Checking Operating System..." "INFO"
      $osVersion = Get-OSVersion
      Write-Log "Detected OS version for OU mapping: $osVersion" "SUCCESS"

      # Step 2: Get computer OU details
      Write-Log "Retrieving computer OU details via ADSI..." "INFO"
      $ouDetails = Get-ComputerOUDetails
      Write-Log "Computer OU details retrieved successfully" "SUCCESS"

      # Step 3: Determine GPO name based on OU hierarchy
      $gpoType = if ($ouDetails.IsMSG) { "MSG" } else { "Windows" }
      $gpoName = "SVR_${gpoType}_${osVersion}_RDS"
      $securityGroup = "SVR_${gpoType}_${osVersion}_RDS"

      Write-Log "Detected OU type: $gpoType" "INFO"
      Write-Log "Target GPO: $gpoName" "INFO"
      Write-Log "Target Security Group: $securityGroup" "INFO"

      # Step 4: Apply GPO to OU (includes link check)
      Write-Log "Checking existing GPO link status..." "INFO"
      $gpoApplied = Apply-GPOToOU -OUPath $ouDetails.OUPath -GPOName $gpoName -OULevel $ouDetails.OULevel

      if ($gpoApplied) {
          Write-Log "GPO validation completed (already linked, or newly linked)." "SUCCESS"
      }
      else {
          Write-Log "GPO linking failed. Continuing with other tasks..." "WARN"
      }

      # Step 5: Add computer to security group
      Write-Log "Adding computer to security group..." "INFO"
      $groupAdded = Add-ComputerToGroup -GroupName $securityGroup -ComputerDN $ouDetails.DistinguishedName

      if (-not $groupAdded) {
          Write-Log "Failed to add computer to security group" "WARN"
      }

      # Step 6: Check and install RDS role (with Event Logging)
      Write-Log "Checking RDS role installation..." "INFO"
      $rdsInstalled = Install-RDSRole

      if (-not $rdsInstalled) {
          Write-Log "RDS role installation failed or was not needed" "WARN"
      }

      # Step 7: Force GPO update
      Write-Log "Updating Group Policy..." "INFO"
      $gpUpdated = Invoke-GPUpdate

      # Step 8: Reboot server
      Write-Log "All tasks completed. Server will reboot in 60 seconds..." "INFO"

      # Schedule reboot (short delay)
      Start-Sleep -Seconds 5
      Write-Log "Initiating system reboot..." "INFO"
      Restart-Computer -Force

      Write-Log "Reboot command issued" "INFO"
      Write-Log "========== RDS Configuration Script Completed ==========" "SUCCESS"

  }
  catch {
      Write-Log "Script execution failed with error: $_" "ERROR"
      Write-Log "========== RDS Configuration Script Failed ==========" "ERROR"
      exit 1
  }
}

# Entry point
Main
