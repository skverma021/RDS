# ANSBL-NonApp-IMP-SMTP-develop


This document contains the complete project hierarchy and the full content of every project file.


## Project File and Folder Hierarchy


```text
ANSBL-NonApp-IMP-SMTP-develop/
+-- PROJECT_STRUCTURE.md
+-- README.md
+-- feature_promotion.yml
+-- job_templates.yml
+-- playbook.yml
+-- roles/
    |-- SMTP-Configuration/
    |   |-- files/
    |   |   `-- SMTP_configuration.ps1
    |   |-- tasks/
    |   |   `-- main.yml
    |   `-- vars/
    |       `-- main.yml
    `-- vars/
        |-- ntlm.yml
        `-- psrp.yml
```


## Inventory


| Type | Count |
|---|---:|
| Folders | 6 |
| Files | 10 |
| Total items | 16 |


## Complete File Contents


### `README.md`


```text
# ANSBL-NonApp-IMP-SMTP
Repo Initialization
```


### `feature_promotion.yml`


```yaml
---
# Set promote_features: []  before feature branch is merged to develop branch.
promote_features : []
...
```


### `job_templates.yml`


```yaml
---
tower_job_templates :
# Configuration QA-ENT
  - name : Configuration QA-ENT
    playbook : playbook.yml
    description : "Configuration QA-ENT"
    extra_vars :
      inventory_group : qaent
      psrp : true
    job_type : run
    ask_limit_on_launch : true
    ask_inventory_on_launch : true
    allow_simultaneous : true
    ask_variables_on_launch : true
    ask_verbosity_on_launch : true
    ask_job_type_on_launch : true
    permissions : public
    timeout : 13800
    forks : 100
    inventory :
      name : "IMP common inventory"
    credentials :
      - name : pdafansible
        type : Vault
      - name : IMP_WINDOWS_ADM_QA
        type : Machine
      - name : IMP_ANSBL_SVC_DSAUTOEXEC
        type : ADENT
# Configuration AD-ENT
  - name : Configuration AD-ENT
    playbook : playbook.yml
    description : "Configuration AD-ENT"
    extra_vars :
      inventory_group : adent
      psrp : true
    job_type : run
    ask_limit_on_launch : true
    ask_inventory_on_launch : true
    allow_simultaneous : true
    ask_variables_on_launch : true
    ask_verbosity_on_launch : true
    ask_job_type_on_launch : true
    permissions : public
    timeout : 13800
    forks : 100
    inventory :
      name : "IMP common inventory"
    credentials :
      - name : pdafansible
        type : Vault
      - name : IMP_WINDOWS_ADM_AD_AAP
        type : Machine
      - name : IMP_ANSBL_SVC_DSAUTOEXEC
        type : ADENT
# Configuration Dev-Ent
  - name : Configuration DEV ENT
    playbook : playbook.yml
    description : "Configuration DEV ENT"
    extra_vars :
      inventory_group : devent
      psrp : true
    job_type : run
    ask_limit_on_launch : true
    ask_inventory_on_launch : true
    allow_simultaneous : true
    ask_variables_on_launch : true
    ask_verbosity_on_launch : true
    ask_job_type_on_launch : true
    permissions : public
    inventory :
      name : "IMP common inventory"
    credentials :
      - name : PDAFANSIBLE_AAP
        type : Vault
      - name : ctm_vault_udare
        type : Vault
      - name : IMP_WINDOWS_ADM_DEV_AAP
        type : Machine
      - name : IMP_ANSBL_SVC_DSAUTOEXEC_AAP
        type : ADENT
```


### `playbook.yml`


```yaml
---
- name : SMTP-Configuration
  hosts : all
  strategy : free
  gather_facts : false
  become_user : SYSTEM
  become_method : runas
  become : true
  tasks :


  pre_tasks :
    - name : Set at_env
      ansible.builtin.set_fact :
        at_env : "{{ lookup('env', 'at_env') | lower }}"


    - name : Set PSRP value
      when : psrp | default(true) | bool
      ansible.builtin.include_vars : roles/vars/psrp.yml


    - name : Set NTLM values as fallback
      when : "'psrp' not in ansible_connection | default('')"
      ansible.builtin.include_vars : roles/vars/ntlm.yml


    - name : Ping Test
      ansible.windows.win_ping :


    - name : Check winrm status
      ansible.windows.win_service :
        name : WinRM
        start_mode : delayed
        state : started


    - name : Verify WinRm connection
      ansible.windows.win_shell : |
        Test-WSMan
      register : winrm_test_output


    - name : Display Winrm connection status
      ansible.builtin.debug :
        msg : "{{winrm_test_output.stdout}}"


  roles :
    - SMTP-Configuration


...
```


### `roles/SMTP-Configuration/files/SMTP_configuration.ps1`


```powershell
<#
. SYNOPSIS
   Automates the configuration of Windows Server for SMTP service enablement and policy enforcement.


.AUTHOR
   Sunil Kumar


.VERSION
   1.0.0


. DESCRIPTION
   This script performs several steps using ADSI (no external PowerShell AD or GPO modules required):
     1. Logs all activities to C:\IPE\Logs\SMTP_configuration.log.
     2. Determines OS version (2012 / 2016 / 2019 / 2022) to derive year-based OU path.
     3. Detects the current Active Directory domain environment segment (AD-ENT / QA-ENT / DEV-ENT) from the naming context.
     4. Builds the target OU DN in the pattern: OU=<Year>,OU=Testing,OU=SVR,OU=ENT,DC=ent,DC=wfb,DC=bank,DC=<EnvSegment>.
     5. Retrieves computer object DN via ADSI.
     6. Locates the GPO (SVR_Windows_SMTP_Enable) and links it to the target OU by updating the OU’s gPLink attribute if not already present.
     7. Ensures the computer is a member of the security group SVR_Windows_SMTP_Enable.
     8. Installs the SMTP-Server feature (Install-WindowsFeature) if available and not already installed.
     9. Forces Group Policy update and reboots if the feature installation reports a restart requirement.


. NOTES
   - Pure ADSI / LDAP operations; no dependency on RSAT / GroupPolicy / ActiveDirectory PowerShell modules.
   - Must run under credentials permitted to:
       a) Read computer and group objects
       b) Modify OU gPLink attribute
       c) Modify group membership (member attribute)
       d) Install Windows Features locally
   - Event Log Source: SMTP-Automation (Application log).


.EVENT IDS
   7101: SMTP feature installed successfully (may require reboot)
   7102: SMTP feature or group/GPO state already satisfied (no change)
   7103: Error/failure (installation, GPO link failure, group membership failure)
   7104: Computer added to security group
   7105: GPO linked to target OU


   View in Event Viewer:
     Log: Application
     Source: SMTP-Automation


.DISCLAIMER
   WARNING AND DISCLAIMER OF LIABILITY


   This SMTP Configuration Script is provided "AS IS" without warranty of any kind. The FHP Team:
     1. Makes no warranties (express or implied) regarding functionality or reliability
     2. Is not responsible for any direct, indirect, incidental, special, or consequential damages
     3. Is not liable for modifications made by third parties
     4. Cannot guarantee performance if altered from original form
     5. Assumes no responsibility for impacts from unauthorized changes


   USAGE AGREEMENT:
     By executing this script you confirm you have:
       a) Reviewed the full source
       b) Tested in non-production
       c) Understood intended system changes
       d) Prepared necessary backups
       e) Accepted all operational risks


   SECURITY NOTICE:
     Unauthorized tampering may:
       * Compromise security posture
       * Introduce instability
       * Cause non-compliant configurations
       * Lead to unintended changes


   MODIFICATION POLICY:
     All changes must be:
       * Approved via formal change control
       * Tested prior to deployment
       * Documented for traceability
       * Validated for security compliance


   © FHP Team : Last Modified: November 20, 2025
#>


#======================== CONFIG ========================#
$LogFile           = 'C:\IPE\Logs\SMTP_configuration.log'
$EventSource       = 'SMTP-Automation'
$EventLogName      = 'Application'
$GpoDisplayName    = 'SVR_Windows_SMTP_Enable'
$SecurityGroupName = 'SVR_Windows_SMTP_Enable'


# Domain suffix mapping
$DomainSuffixMap = @ {
  'AD'  = 'DC=ent,DC=wfb,DC=bank,DC=AD'
  'QA'  = 'DC=ent,DC=wfb,DC=bank,DC=QA'
  'DEV' = 'DC=ent,DC=wfb,DC=bank,DC=DEV'
}


# Build numbers (primary releases)
$BuildMap = @ {
  9600  = '2012'   # (Fallback for 2012R2 if needed)
  9431  = '2012'   # Preview fallback
  9200  = '2012'
  14393 = '2016'
  17763 = '2019'
  20348 = '2022'
}


$RebootNeeded = $false


#==================== SUPPORT FUNCTIONS =================#
function Ensure-LogFile {
  try {
    $dir = Split-Path $LogFile -Parent
    if (-not ( Test-Path $dir )) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (-not ( Test-Path $LogFile )) { New-Item -ItemType File -Path $LogFile -Force | Out-Null }
  } catch { Write-Warning "Unable to ensure log file path: $_ " }
}


function Write-Log {
  param ([ string ] $Message ,[ string ] $Level = 'INFO' )
  $timestamp = ( Get-Date ).ToString( 'yyyy-MM-dd HH:mm:ss' )
  $line = " $timestamp [ $Level ] $Message "
  Add-Content -Path $LogFile -Value $line
  Write-Host $line
}


function Write-Event {
  param (
    [ string ] $Message ,
    [ int ] $EventId ,
    [ System.Diagnostics.EventLogEntryType ] $Type = [ System.Diagnostics.EventLogEntryType ]::Information
  )
  try {
    if (-not [ System.Diagnostics.EventLog ]::SourceExists( $EventSource )) {
      [ System.Diagnostics.EventLog ]::CreateEventSource( $EventSource , $EventLogName )
    }
    $evt = New-Object System.Diagnostics.EventLog
    $evt.Log = $EventLogName
    $evt.Source = $EventSource
    $evt.WriteEntry ( $Message , $Type , $EventId )
  } catch {
    Write-Log "Failed to write event ( $EventId ): $_ " 'WARN'
  }
}


function Get-DefaultNamingContext {
  ([ ADSI ] "LDAP://RootDSE" ).defaultNamingContext
}


function Get-EnvSegment {
  $dn = Get-DefaultNamingContext
  # Last DC= value assumed environment (AD / QA / DEV)
  $lastDc = ( $dn -split ',' ) | Where-Object { $_ -match '^DC=' } | Select-Object -Last 1
  if ( $lastDc ) { return ( $lastDc -replace '^DC=' , '' ).ToUpper() }
  return $null
}


function Get-ComputerAdObject {
  param ([ string ] $ComputerName )
  $base = Get-DefaultNamingContext
  $searcher = New-Object System.DirectoryServices.DirectorySearcher([ ADSI ] "LDAP:// $base " )
  $searcher.Filter = "(&(objectClass=computer)(sAMAccountName= $ComputerName $))"
  $searcher.PageSize = 1000
  $res = $searcher.FindOne ()
  if ( $res ) { return $res.GetDirectoryEntry () }
  return $null
}


function Get-GpoGuidByDisplayName {
  param ([ string ] $DisplayName )
  $base = Get-DefaultNamingContext
  $gpoContainer = "LDAP://CN=Policies,CN=System, $base "
  $searcher = New-Object System.DirectoryServices.DirectorySearcher([ ADSI ] $gpoContainer )
  $searcher.Filter = "(&(objectClass=groupPolicyContainer)(displayName= $DisplayName ))"
  $searcher.PageSize = 500
  $res = $searcher.FindOne ()
  if ( $res ) {
    $dn = $res.Properties [ 'distinguishedname' ][ 0 ]
    if ( $dn -match 'CN=\{([0-9A-Fa-f-]+)\}' ) {
      return $Matches [ 1 ].ToUpper()
    }
  }
  return $null
}


function OU-HasGpoLink {
  param ([ string ] $OuDn ,[ string ] $GpoGuid )
  $ou = [ ADSI ] "LDAP:// $OuDn "
  $gPLink = ( $ou.gPLink | ForEach-Object { $_ }) -join ''
  return ( $gPLink -like "* $GpoGuid *" )
}


function Link-GpoToOu {
  param ([ string ] $OuDn ,[ string ] $GpoGuid )
  $ou = [ ADSI ] "LDAP:// $OuDn "
  $existing = ( $ou.gPLink | ForEach-Object { $_ }) -join ''
  if ([ string ]::IsNullOrWhiteSpace( $existing )) { $existing = '' }
  $base = Get-DefaultNamingContext
  $newLink = "[LDAP://cn={ $GpoGuid },cn=policies,cn=system, $base ;0]"
  if ( $existing -like "* $GpoGuid *" ) {
    Write-Log "GPO { $GpoGuid } already linked to $OuDn "
    return $false
  }
  $ou.Put ( 'gPLink' , $newLink + $existing )
  $ou.SetInfo ()
  Write-Log "GPO { $GpoGuid } linked to $OuDn "
  return $true
}


function Get-GroupObject {
  param ([ string ] $GroupName )
  $base = Get-DefaultNamingContext
  $searcher = New-Object System.DirectoryServices.DirectorySearcher([ ADSI ] "LDAP:// $base " )
  $searcher.Filter = "(&(objectClass=group)(|(cn= $GroupName )(sAMAccountName= $GroupName )))"
  $searcher.PageSize = 1000
  $res = $searcher.FindOne ()
  if ( $res ) { return $res.GetDirectoryEntry () }
  return $null
}


function Add-ComputerToGroup {
  param (
    [ System.DirectoryServices.DirectoryEntry ] $ComputerEntry ,
    [ System.DirectoryServices.DirectoryEntry ] $GroupEntry
  )
  $computerDn = $ComputerEntry.distinguishedName
  $members = @ ( $GroupEntry.member )
  if ( $members -contains $computerDn ) {
    Write-Log "Computer already member of $( $GroupEntry.cn ) "
    return $false
  }
  $GroupEntry.Add ( "LDAP:// $computerDn " )
  $GroupEntry.SetInfo ()
  Write-Log "Added computer to group $( $GroupEntry.cn ) "
  return $true
}


function Get-TargetYear {
  $ver = [ Environment ]::OSVersion.Version
  if ( $ver.Major -eq 6 -and ( $ver.Minor -in 2 , 3 )) { return '2012' }
  if ( $ver.Major -eq 10 ) {
    $build = $ver.Build
    if ( $BuildMap.ContainsKey ( $build )) { return $BuildMap [ $build ] }
    # Fallback heuristics
    if ( $build -lt 16000 ) { return '2016' }
    if ( $build -lt 19000 ) { return '2019' }
    return '2022'
  }
  return '2019'   # Fallback default
}


function Build-TargetOuDn {
  param ([ string ] $Year ,[ string ] $EnvSegment )
  if (-not $DomainSuffixMap.ContainsKey ( $EnvSegment )) {
    Write-Log "Environment segment ' $EnvSegment ' not in mapping, using current domain suffix." 'WARN'
    return "OU= $Year ,OU=Testing,OU=SVR,OU=ENT," + "Get-DefaultNamingContext"
  }
  $suffix = $DomainSuffixMap [ $EnvSegment ]
  return "OU= $Year ,OU=Testing,OU=SVR,OU=ENT, $suffix "
}


function Is-SmtpInstalled {
  try {
    Import-Module ServerManager -ErrorAction Stop
    $f = Get-WindowsFeature -Name SMTP-Server -ErrorAction SilentlyContinue
    if (-not $f ) { return $null }   # Feature not found on this OS
    return ( $f.Installed -eq $true )
  } catch {
    Write-Log "Failed checking Windows Feature SMTP-Server: $_ " 'ERROR'
    return $null
  }
}


function Install-Smtp {
  Write-Log "Installing SMTP-Server feature via Install-WindowsFeature"
  try {
    Import-Module ServerManager -ErrorAction Stop
    $f = Get-WindowsFeature -Name SMTP-Server -ErrorAction SilentlyContinue
    if (-not $f ) {
      Write-Log "SMTP-Server feature not available on this OS." 'ERROR'
      return $false
    }
    if ( $f.Installed ) {
      Write-Log "SMTP-Server already installed (WindowsFeature)." 'INFO'
      return $true
    }
    $res = Install-WindowsFeature -Name SMTP-Server -IncludeManagementTools -ErrorAction Stop
    if ( $res.Success ) {
      Write-Log "Install-WindowsFeature reported success."
      if ( $res.RestartNeeded -eq 'Yes' ) { return 'Reboot' } else { return $true }
    } else {
      Write-Log "Install-WindowsFeature did not report success." 'ERROR'
      return $false
    }
  } catch {
    Write-Log "Exception during Install-WindowsFeature: $_ " 'ERROR'
    return $false
  }
}


#======================== MAIN ==========================#
Ensure-LogFile
Write-Log "---- START MULTI-DOMAIN SMTP CONFIGURATION ----"


try {
  $computerName = $ env: COMPUTERNAME
  Write-Log "Computer Name: $computerName "


  $envSegment = Get-EnvSegment
  if (-not $envSegment ) { throw "Unable to determine environment segment (AD/QA/DEV) from domain." }
  Write-Log "Environment Segment: $envSegment "


  $year = Get-TargetYear
  Write-Log "OS Version: $year "


  $targetOu = Build-TargetOuDn -Year $year -EnvSegment $envSegment
  Write-Log "Target OU DN: $targetOu "


  $compEntry = Get-ComputerAdObject -ComputerName $computerName
  if (-not $compEntry ) { throw "Computer object ' $computerName ' not found in AD." }
  $computerDn = $compEntry.distinguishedName
  Write-Log "Computer DN: $computerDn "


  $gpoGuid = Get-GpoGuidByDisplayName -DisplayName $GpoDisplayName
  if (-not $gpoGuid ) { throw "GPO ' $GpoDisplayName ' not found in domain." }
  Write-Log "GPO GUID: $gpoGuid "


  # Link GPO
  if (-not (OU-HasGpoLink -OuDn $targetOu -GpoGuid $gpoGuid )) {
    if (Link-GpoToOu -OuDn $targetOu -GpoGuid $gpoGuid ) {
      # Write-Event "Linked GPO $GpoDisplayName to $targetOu" 7105
    }
  } else {
    Write-Log "GPO already linked to $targetOu "
  }


  # Security Group membership
  $groupEntry = Get-GroupObject -GroupName $SecurityGroupName
  if (-not $groupEntry ) { throw "Security group ' $SecurityGroupName ' not found." }
  if ( Add-ComputerToGroup -ComputerEntry $compEntry -GroupEntry $groupEntry ) {
    #Write-Event "Computer added to group $SecurityGroupName" 7104
  } else {
    #Write-Event "Computer already in group $SecurityGroupName" 7102
  }


    # SMTP Feature
    $featureState = Is-SmtpInstalled
    if ( $featureState -eq $true ) {
      Write-Log "SMTP-Server feature already installed."
      Write-Event "SMTP feature already installed" 7102
    } elseif ( $featureState -eq $null ) {
      Write-Log "SMTP-Server feature not found; skipping install." 'ERROR'
      Write-Event "SMTP feature not available on this OS" 7103 ([ System.Diagnostics.EventLogEntryType ]::Error)
      throw "SMTP-Server feature not available on this OS."
    } else {
      $installResult = Install-Smtp
      if ( $installResult -eq 'Reboot' ) {
        Write-Event "SMTP feature installed" 7101
        $RebootNeeded = $true
      } elseif ( $installResult -eq $true ) {
        Write-Event "SMTP feature installed successfully" 7101
      } else {
        Write-Event "SMTP feature installation failed" 7103 ([ System.Diagnostics.EventLogEntryType ]::Error)
        throw "SMTP installation failed."
      }
    }


  Write-Log "Running gpupdate /force"
  & gpupdate /force | ForEach-Object { Write-Log $_ 'DETAIL' }


  if ( $RebootNeeded ) {
    Write-Log "Reboot required. Restarting in 30 seconds."
    shutdown.exe /r /t 30 /c "SMTP feature installed – automated reboot" /f
  } else {
    Write-Log "No reboot required."
  }


  Write-Log "---- SMTP CONFIGURATION COMPLETE ----"


} catch {
  Write-Log "ERROR: $_ " 'ERROR'
  Write-Event "SMTP automation error: $_ " 7103 ([ System.Diagnostics.EventLogEntryType ]::Error)
  exit 1
}


exit 0
```


### `roles/SMTP-Configuration/tasks/main.yml`


```yaml
---
- name : Copy script to server
  ansible.windows.win_copy :
    src : "{{ copy_script }}"
    dest : "{{ file_dest_path }}"
- name : Executing the script
  ansible.windows.win_shell : |
    & "{{ file_dest_path }}"
  register : product_out
  failed_when : product_out.rc != 0


- name : Set log entry
  ansible.builtin.set_fact :
    log_message : "{{ copy_script }} complete"


- name : Display output
  ansible.builtin.debug :
    var : product_out
...
```


### `roles/SMTP-Configuration/vars/main.yml`


```yaml
---
copy_script : SMTP_configuration.ps1
file_dest_path : C:\Temp\SMTP_configuration.ps1
```


### `roles/vars/ntlm.yml`


```yaml
ansible_connection : winrm
ansible_port : 5985
ansible_winrm_server_cert_validation : ignore
ansible_winrm_operation_timeout_sec : 3300
ansible_winrm_read_timeout_sec : 3600
ansible_winrm_connection_timeout : 3600
ansible_winrm_transport : ntlm
ansible_pipelining : true
```


### `roles/vars/psrp.yml`


```yaml
ansible_connection : psrp
ansible_port : 5985
ansible_psrp_cert_validation : ignore
ansible_psrp_connection_timeout : 3600
ansible_psrp_operation_timeout : 3600
ansible_psrp_read_timeout : 3900
ansible_pipelining : true
ansible_psrp_auth : ntlm
ansible_psrp_reconnection_backoff : 5
ansible_psrp_reconnection_retries : 10
```


### `PROJECT_STRUCTURE.md`


This file is the single consolidated document containing the hierarchy and the contents of all project files listed above.