<#
 Enterprise Patch Manager v1.15
 Author: Sunil Kumar
 Parallel Execution + HTML Report + GUI Results Grid + ServiceNow Validation
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Data

# ---------------- Paths ----------------
$BaseLogDir = "C:\ipe\logs\Uninstall patch"
New-Item -ItemType Directory -Path $BaseLogDir -Force | Out-Null

$Today = (Get-Date).ToString("yyyyMMdd")
$LogFile = Join-Path $BaseLogDir "uninstall_$Today.log"
$CsvReport = Join-Path $BaseLogDir "Uninstall_Report_$Today.csv"
$InstalledCsv = Join-Path $BaseLogDir "Installed_Updates_$Today.csv"
$HtmlReport = Join-Path $BaseLogDir "Patch_Report_$Today.html"

$FormTitle = "Enterprise Patch Manager v1.15 - Wells Fargo"

# ---------------- ServiceNow Configuration ----------------
$ServiceNowConfig = [ordered]@{
    Enabled            = $true
    InstanceUrl        = $env:SNOW_INSTANCE_URL
    Username           = $env:SNOW_USERNAME
    Password           = $env:SNOW_PASSWORD
    PromptForCredential = $true
    IncidentTable      = "incident"
    ChangeRequestTable = "change_request"
    BlockedStatuses    = @("draft","closed","resolved")
    TimeoutSec         = 30
}

$Script:StoredCreds = $null
$Script:ServiceNowCred = $null
$Script:AuthorizedTicket = ""
$Script:Results = @()
$Script:Installed = @()

# ---------------- GUI ----------------
$Form = New-Object System.Windows.Forms.Form
$Form.Text = $FormTitle
$Form.Size = New-Object System.Drawing.Size(860,780)
$Form.StartPosition = "CenterScreen"
$Form.MaximizeBox = $false

$GrpDomain = New-Object System.Windows.Forms.GroupBox -Property @{
    Text = "Domain"
    Location = New-Object System.Drawing.Point(20,8)
    Size = New-Object System.Drawing.Size(520,52)
}
$Form.Controls.Add($GrpDomain)

$RdoCorp = New-Object System.Windows.Forms.RadioButton -Property @{
    Text = "ent.wfb.bank.corp"
    Location = New-Object System.Drawing.Point(12,20)
    AutoSize = $true
    Checked = $true
}
$GrpDomain.Controls.Add($RdoCorp)

$RdoQa = New-Object System.Windows.Forms.RadioButton -Property @{
    Text = "ent.wfb.bank.qa"
    Location = New-Object System.Drawing.Point(180,20)
    AutoSize = $true
}
$GrpDomain.Controls.Add($RdoQa)

$RdoDev = New-Object System.Windows.Forms.RadioButton -Property @{
    Text = "ent.wfb.bank.dev"
    Location = New-Object System.Drawing.Point(330,20)
    AutoSize = $true
}
$GrpDomain.Controls.Add($RdoDev)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "Servers:"
    Location = New-Object System.Drawing.Point(20,66)
    AutoSize = $true
}))

$TxtServers = New-Object System.Windows.Forms.TextBox -Property @{
    Multiline = $true
    Location = New-Object System.Drawing.Point(20,86)
    Size = New-Object System.Drawing.Size(800,80)
}
$Form.Controls.Add($TxtServers)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "KB Numbers (optional):"
    Location = New-Object System.Drawing.Point(20,176)
    AutoSize = $true
}))

$TxtKB = New-Object System.Windows.Forms.TextBox -Property @{
    Multiline = $true
    Location = New-Object System.Drawing.Point(20,196)
    Size = New-Object System.Drawing.Size(800,80)
}
$Form.Controls.Add($TxtKB)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "ServiceNow Ticket (INC/CRQ):"
    Location = New-Object System.Drawing.Point(20,286)
    AutoSize = $true
}))

$TxtTicket = New-Object System.Windows.Forms.TextBox -Property @{
    Location = New-Object System.Drawing.Point(20,306)
    Size = New-Object System.Drawing.Size(280,25)
    CharacterCasing = "Upper"
}
$Form.Controls.Add($TxtTicket)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "Install Date (used when KB list is blank):"
    Location = New-Object System.Drawing.Point(20,344)
    AutoSize = $true
}))

$DatePicker = New-Object System.Windows.Forms.DateTimePicker
$DatePicker.Location = New-Object System.Drawing.Point(20,366)
$DatePicker.Size = New-Object System.Drawing.Size(200,25)
$DatePicker.Format = [System.Windows.Forms.DateTimePickerFormat]::Short
$DatePicker.Value = Get-Date
$Form.Controls.Add($DatePicker)

$BtnCred = New-Object System.Windows.Forms.Button -Property @{
    Text = "Set Credentials"
    Location = New-Object System.Drawing.Point(560,16)
    Size = New-Object System.Drawing.Size(170,40)
}
$Form.Controls.Add($BtnCred)

$BtnUninstall = New-Object System.Windows.Forms.Button -Property @{
    Text = "Parallel Uninstall"
    Location = New-Object System.Drawing.Point(430,360)
    Size = New-Object System.Drawing.Size(170,40)
    BackColor = "LightCoral"
}
$Form.Controls.Add($BtnUninstall)

$BtnView = New-Object System.Windows.Forms.Button -Property @{
    Text = "View Installed Updates"
    Location = New-Object System.Drawing.Point(620,360)
    Size = New-Object System.Drawing.Size(200,40)
    BackColor = "LightSteelBlue"
}
$Form.Controls.Add($BtnView)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "Progress:"
    Location = New-Object System.Drawing.Point(20,414)
    AutoSize = $true
}))

$ProgressBar = New-Object System.Windows.Forms.ProgressBar
$ProgressBar.Location = New-Object System.Drawing.Point(90,412)
$ProgressBar.Size = New-Object System.Drawing.Size(550,22)
$ProgressBar.Minimum = 0
$ProgressBar.Maximum = 100
$ProgressBar.Value = 0
$Form.Controls.Add($ProgressBar)

$LblProgress = New-Object System.Windows.Forms.Label -Property @{
    Text = "Idle"
    Location = New-Object System.Drawing.Point(650,415)
    AutoSize = $true
}
$Form.Controls.Add($LblProgress)

$Form.Controls.Add((New-Object System.Windows.Forms.Label -Property @{
    Text = "Activity Log:"
    Location = New-Object System.Drawing.Point(20,444)
    AutoSize = $true
}))

$TxtOutput = New-Object System.Windows.Forms.TextBox -Property @{
    Multiline = $true
    ReadOnly = $true
    ScrollBars = "Vertical"
    Location = New-Object System.Drawing.Point(20,464)
    Size = New-Object System.Drawing.Size(720,185)
}
$Form.Controls.Add($TxtOutput)

$BtnClear = New-Object System.Windows.Forms.Button -Property @{
    Text = "Clear Output"
    Location = New-Object System.Drawing.Point(570,668)
    Size = New-Object System.Drawing.Size(170,25)
    BackColor = "Gainsboro"
}
$Form.Controls.Add($BtnClear)

# ---------------- Functions ----------------
function Write-UI {
    param([string]$Msg)

    $Line = "[$(Get-Date -Format 'HH:mm:ss')] $Msg"
    $TxtOutput.AppendText("$Line`r`n")
    $TxtOutput.SelectionStart = $TxtOutput.Text.Length
    $TxtOutput.ScrollToCaret()
    Add-Content -Path $LogFile -Value $Line
}

function Show-Message {
    param(
        [string]$Message,
        [string]$Title = $FormTitle
    )

    [void][System.Windows.Forms.MessageBox]::Show(
        $Message,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

function Escape-Html {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) {
        return ""
    }

    return [System.Security.SecurityElement]::Escape([string]$Value)
}

function Get-SelectedDomain {
    if ($RdoCorp.Checked) { return $RdoCorp.Text }
    if ($RdoQa.Checked) { return $RdoQa.Text }
    return $RdoDev.Text
}

function Get-NormalizedTicketNumber {
    param([string]$TicketNumber)

    $Value = ([string]$TicketNumber).Trim().ToUpperInvariant()
    if (-not $Value) {
        return ""
    }

    if ($Value -notmatch '^(INC|CRQ)\d+$') {
        throw "Enter a valid ServiceNow ticket number in INC######## or CRQ######## format."
    }

    return $Value
}

function Get-ServiceNowCredential {
    if (-not $ServiceNowConfig.Enabled) {
        return $null
    }

    if ($Script:ServiceNowCred) {
        return $Script:ServiceNowCred
    }

    if ([string]::IsNullOrWhiteSpace($ServiceNowConfig.Username) -or [string]::IsNullOrWhiteSpace($ServiceNowConfig.Password)) {
        if ($ServiceNowConfig.PromptForCredential) {
            $Script:ServiceNowCred = Get-Credential -Message "Enter ServiceNow API credentials"
            return $Script:ServiceNowCred
        }

        return $null
    }

    $SecurePassword = ConvertTo-SecureString $ServiceNowConfig.Password -AsPlainText -Force
    $Script:ServiceNowCred = New-Object System.Management.Automation.PSCredential($ServiceNowConfig.Username, $SecurePassword)
    return $Script:ServiceNowCred
}

function Test-ServiceNowTicketStatus {
    param(
        [string]$TicketNumber,
        [string]$StatusText
    )

    $NormalizedStatus = ([string]$StatusText).Trim().ToLowerInvariant()
    if (-not $NormalizedStatus) {
        return [pscustomobject]@{
            IsAllowed = $false
            Status    = "UNKNOWN"
            Reason    = "ServiceNow returned an empty status for $TicketNumber."
        }
    }

    foreach ($BlockedStatus in @($ServiceNowConfig.BlockedStatuses)) {
        if ($NormalizedStatus -match ("(^|\W){0}(\W|$)" -f [regex]::Escape($BlockedStatus))) {
            return [pscustomobject]@{
                IsAllowed = $false
                Status    = $StatusText
                Reason    = "ServiceNow ticket $TicketNumber is in status '$StatusText', which is not allowed for uninstall authorization."
            }
        }
    }

    return [pscustomobject]@{
        IsAllowed = $true
        Status    = $StatusText
        Reason    = ""
    }
}

function Test-ServiceNowTicket {
    param([string]$TicketNumber)

    if (-not $ServiceNowConfig.Enabled) {
        throw "ServiceNow validation is disabled in the configuration."
    }

    if ([string]::IsNullOrWhiteSpace($ServiceNowConfig.InstanceUrl)) {
        throw "ServiceNow InstanceUrl is not configured. Set SNOW_INSTANCE_URL or update the ServiceNow configuration section."
    }

    $NormalizedTicket = Get-NormalizedTicketNumber -TicketNumber $TicketNumber
    if (-not $NormalizedTicket) {
        throw "Please enter a ServiceNow INC or CRQ ticket number before uninstalling."
    }

    $Credential = Get-ServiceNowCredential
    if (-not $Credential) {
        throw "ServiceNow API credentials are not configured. Set SNOW_USERNAME and SNOW_PASSWORD or update the ServiceNow configuration section."
    }

    $TableName = switch -Regex ($NormalizedTicket) {
        '^INC' { $ServiceNowConfig.IncidentTable; break }
        '^CRQ' { $ServiceNowConfig.ChangeRequestTable; break }
        default { throw "Unsupported ServiceNow ticket prefix for $NormalizedTicket." }
    }

    $StateFields = switch -Regex ($NormalizedTicket) {
        '^INC' { 'number,sys_id,state,incident_state' ; break }
        '^CRQ' { 'number,sys_id,state' ; break }
        default { 'number,sys_id,state' }
    }

    $BaseUri = $ServiceNowConfig.InstanceUrl.TrimEnd('/')
    $EncodedTicket = [uri]::EscapeDataString($NormalizedTicket)
    $Uri = "{0}/api/now/table/{1}?sysparm_limit=1&sysparm_display_value=true&sysparm_fields={2}&sysparm_query=number={3}" -f $BaseUri, $TableName, $StateFields, $EncodedTicket

    try {
        $Response = Invoke-RestMethod -Method Get -Uri $Uri -Credential $Credential -Headers @{ Accept = 'application/json' } -TimeoutSec $ServiceNowConfig.TimeoutSec -ErrorAction Stop
    }
    catch {
        throw "ServiceNow validation failed for $NormalizedTicket. $($_.Exception.Message)"
    }

    $Records = @($Response.result)
    if ($Records.Count -eq 0) {
        return [pscustomobject]@{
            Exists      = $false
            Ticket      = $NormalizedTicket
            Table       = $TableName
            State       = ""
            IsAllowed   = $false
            BlockReason = "ServiceNow ticket $NormalizedTicket was not found."
        }
    }

    $Record = $Records[0]
    $StatusText = if ($Record.PSObject.Properties.Name -contains 'incident_state' -and $Record.incident_state) {
        [string]$Record.incident_state
    }
    else {
        [string]$Record.state
    }
    $StatusValidation = Test-ServiceNowTicketStatus -TicketNumber $NormalizedTicket -StatusText $StatusText

    return [pscustomobject]@{
        Exists      = $true
        Ticket      = [string]$Record.number
        Table       = $TableName
        State       = $StatusValidation.Status
        IsAllowed   = $StatusValidation.IsAllowed
        BlockReason = $StatusValidation.Reason
    }
}

function Set-Progress {
    param(
        [int]$Completed,
        [int]$Total,
        [string]$Activity = "Processing"
    )

    $SafeTotal = if ($Total -gt 0) { $Total } else { 1 }
    $Percent = [Math]::Min(100, [Math]::Max(0, [int](($Completed * 100) / $SafeTotal)))

    $ProgressBar.Value = $Percent
    $LblProgress.Text = "${Activity}: $Completed/$Total ($Percent%)"
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-UiBusy {
    param(
        [bool]$IsBusy,
        [string]$Activity = ""
    )

    $BtnUninstall.Enabled = -not $IsBusy
    $BtnView.Enabled = -not $IsBusy
    $BtnCred.Enabled = -not $IsBusy
    $BtnClear.Enabled = -not $IsBusy

    $TxtServers.ReadOnly = $IsBusy
    $TxtKB.ReadOnly = $IsBusy
    $TxtTicket.ReadOnly = $IsBusy
    $DatePicker.Enabled = -not $IsBusy
    $GrpDomain.Enabled = -not $IsBusy

    if ($IsBusy) {
        $Form.UseWaitCursor = $true
        if ($Activity) {
            $LblProgress.Text = "$Activity in progress..."
        }
    }
    else {
        $Form.UseWaitCursor = $false
        if (-not $Activity) {
            $LblProgress.Text = "Ready"
        }
    }

    [System.Windows.Forms.Application]::DoEvents()
}

function New-HtmlReport {
    param(
        [object[]]$Rows,
        [string]$Path,
        [string]$TicketNumber = ""
    )

    $SafeRows = @($Rows)
    $SuccessCount = @($SafeRows | Where-Object Status -eq "SUCCESS").Count
    $FailedCount = @($SafeRows | Where-Object { $_.Status -in @("FAILED","ERROR") }).Count
    $SkippedCount = @($SafeRows | Where-Object Status -eq "SKIPPED").Count
    $NotFoundCount = @($SafeRows | Where-Object Status -eq "NOT FOUND").Count
    $ReportTicket = $TicketNumber
    if (-not $ReportTicket -and $SafeRows.Count -gt 0) {
        $ReportTicket = [string](@($SafeRows | ForEach-Object {
            if ($_.PSObject.Properties.Name -contains 'Ticket') {
                [string]$_.Ticket
            }
        } | Where-Object { $_ } | Select-Object -Unique) -join ', ')
    }

    $Html = @"
<html>
<head>
<style>
body{font-family:Calibri;margin:20px;}
table{border-collapse:collapse;width:100%;}
th,td{border:1px solid #d0d0d0;padding:6px;text-align:left;font-size:13px;}
th{background:#f4f4f4;}
.success{color:green;}
.failed{color:red;}
.skipped{color:orange;}
.notfound{color:#666666;}
.summary{margin:10px 0 20px 0;padding:10px;background:#f7f7f7;border:1px solid #dcdcdc;}
</style>
</head>
<body>
<h2>Patch Uninstall Report</h2>
<div class='summary'>
<b>Total:</b> $($SafeRows.Count) &nbsp;|&nbsp;
<b>Success:</b> $SuccessCount &nbsp;|&nbsp;
<b>Failed:</b> $FailedCount &nbsp;|&nbsp;
<b>Skipped:</b> $SkippedCount &nbsp;|&nbsp;
<b>Not Found:</b> $NotFoundCount
$(if ($ReportTicket) { "<br/><b>Authorized Ticket:</b> $(Escape-Html $ReportTicket)" } else { "" })
</div>
<table>
<tr>
    <th>Ticket</th>
    <th>Server</th>
    <th>KB</th>
    <th>Description</th>
    <th>Installed On</th>
    <th>Status</th>
    <th>Method</th>
    <th>Criteria</th>
    <th>Error</th>
</tr>
"@

    if ($SafeRows.Count -eq 0) {
        $Html += "<tr><td colspan='9'>No uninstall results available.</td></tr>"
    }
    else {
        foreach ($R in $SafeRows) {
            $CssClass = switch ($R.Status) {
                "SUCCESS"   { "success" }
                "SKIPPED"   { "skipped" }
                "NOT FOUND" { "notfound" }
                default     { "failed" }
            }

            $RowTicket = if ($R.PSObject.Properties.Name -contains 'Ticket') { [string]$R.Ticket } else { $ReportTicket }
            $Html += "<tr class='$CssClass'><td>$(Escape-Html $RowTicket)</td><td>$(Escape-Html $R.Server)</td><td>$(Escape-Html $R.KB)</td><td>$(Escape-Html $R.Description)</td><td>$(Escape-Html $R.InstalledOn)</td><td>$(Escape-Html $R.Status)</td><td>$(Escape-Html $R.Method)</td><td>$(Escape-Html $R.Criteria)</td><td>$(Escape-Html $R.Error)</td></tr>"
        }
    }

    $Html += "</table></body></html>"
    Set-Content -Path $Path -Value $Html -Encoding UTF8
}

function Process-Server {
    param(
        [string]$Server,
        [string[]]$KBs,
        [pscredential]$Cred,
        [string]$Domain,
        [string]$Mode,
        [datetime]$SelectedDate,
        [string]$TicketNumber = ""
    )

    $ServerName = $Server.Trim()
    if (-not $ServerName) {
        return
    }

    if ($ServerName -notmatch "\.") {
        $ServerName = "$ServerName.$Domain"
    }

    $Output = New-Object System.Collections.Generic.List[object]

    try {
        $HotFixes = Invoke-Command -ComputerName $ServerName -Credential $Cred -ErrorAction Stop -ScriptBlock {
            Get-HotFix |
                Sort-Object InstalledOn, HotFixID |
                Select-Object HotFixID, Description, InstalledOn, InstalledBy
        }

        if ($Mode -eq "VIEW") {
            foreach ($Fix in $HotFixes) {
                $InstalledOn = ""
                if ($Fix.InstalledOn) {
                    try {
                        $InstalledOn = ([datetime]$Fix.InstalledOn).ToString("yyyy-MM-dd HH:mm:ss")
                    }
                    catch {
                        $InstalledOn = [string]$Fix.InstalledOn
                    }
                }

                $Output.Add([pscustomobject]@{
                    Server      = $ServerName
                    KB          = [string]$Fix.HotFixID
                    Description = [string]$Fix.Description
                    InstalledOn = $InstalledOn
                    InstalledBy = [string]$Fix.InstalledBy
                })
            }

            if ($Output.Count -eq 0) {
                $Output.Add([pscustomobject]@{
                    Server      = $ServerName
                    KB          = ""
                    Description = "No installed hotfixes returned."
                    InstalledOn = ""
                    InstalledBy = ""
                })
            }

            return $Output
        }

        $NormalizedKBs = @($KBs | ForEach-Object {
            $Value = $_.Trim().ToUpper()
            if (-not $Value) { return }
            if ($Value -notmatch "^KB") { "KB$Value" } else { $Value }
        } | Where-Object { $_ })

        $TargetHotFixes = @()
        if ($NormalizedKBs.Count -gt 0) {
            $TargetHotFixes = @($HotFixes | Where-Object { $NormalizedKBs -contains ([string]$_.HotFixID).ToUpper() })
        }
        else {
            $TargetHotFixes = @($HotFixes | Where-Object {
                $_.InstalledOn -and ([datetime]$_.InstalledOn).Date -eq $SelectedDate.Date
            })
        }

        if ($TargetHotFixes.Count -eq 0) {
            $Output.Add([pscustomobject]@{
                Ticket      = $TicketNumber
                Server      = $ServerName
                KB          = if ($NormalizedKBs.Count -gt 0) { $NormalizedKBs -join "," } else { "" }
                Description = "No installed hotfix matched the selected criteria."
                InstalledOn = ""
                Status      = "NOT FOUND"
                Method      = ""
                Criteria    = if ($NormalizedKBs.Count -gt 0) { "KB" } else { "DATE: $($SelectedDate.ToString('yyyy-MM-dd'))" }
                Error       = ""
            })

            return $Output
        }

        $PackageMap = Invoke-Command -ComputerName $ServerName -Credential $Cred -ErrorAction Stop -ScriptBlock {
            Import-Module Dism -ErrorAction SilentlyContinue
            Get-WindowsPackage -Online |
                Where-Object { $_.PackageState -eq "Installed" } |
                Select-Object PackageName, InstallTime, ReleaseType
        }

        foreach ($Fix in $TargetHotFixes) {
            $KbValue = [string]$Fix.HotFixID
            $KbNumber = $KbValue -replace "^KB", ""
            $InstalledOn = ""
            if ($Fix.InstalledOn) {
                try {
                    $InstalledOn = ([datetime]$Fix.InstalledOn).ToString("yyyy-MM-dd HH:mm:ss")
                }
                catch {
                    $InstalledOn = [string]$Fix.InstalledOn
                }
            }

            $Criteria = if ($NormalizedKBs.Count -gt 0) { "KB" } else { "DATE: $($SelectedDate.ToString('yyyy-MM-dd'))" }
            $Succeeded = $false
            $LastError = $null
            $FixInstalledDate = $null
            if ($Fix.InstalledOn) {
                try {
                    $FixInstalledDate = ([datetime]$Fix.InstalledOn).Date
                }
                catch {
                    $FixInstalledDate = $null
                }
            }

            try {
                $WusaResult = Invoke-Command -ComputerName $ServerName -Credential $Cred -ErrorAction Stop -ScriptBlock {
                    $KbId = "KB$using:KbNumber"
                    $TaskName = "EnterprisePatchManager_Uninstall_{0}_{1}" -f $using:KbNumber, ([guid]::NewGuid().ToString('N'))
                    $WusaPath = Join-Path $env:SystemRoot "System32\wusa.exe"
                    $TaskAction = New-ScheduledTaskAction -Execute $WusaPath -Argument "/uninstall /kb:$using:KbNumber /quiet /norestart"
                    $TaskPrincipal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
                    $TaskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -StartWhenAvailable -DontStopIfGoingOnBatteries

                    try {
                        Register-ScheduledTask -TaskName $TaskName -Action $TaskAction -Principal $TaskPrincipal -Settings $TaskSettings -Force | Out-Null
                        Start-ScheduledTask -TaskName $TaskName

                        $LastTaskResult = $null
                        for ($Attempt = 0; $Attempt -lt 72; $Attempt++) {
                            Start-Sleep -Seconds 5
                            $TaskState = (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue).State
                            $TaskInfo = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
                            if ($null -eq $TaskInfo -or $null -eq $TaskState) {
                                break
                            }

                            $LastTaskResult = [uint32]$TaskInfo.LastTaskResult
                            if ($TaskState -ne 'Running' -and $TaskInfo.LastRunTime -gt [datetime]::MinValue) {
                                break
                            }
                        }

                        $StillInstalled = $null -ne (Get-HotFix -Id $KbId -ErrorAction SilentlyContinue)
                        $FinalExitCode = if ($null -ne $LastTaskResult) { $LastTaskResult } else { [uint32]0 }
                        [pscustomobject]@{
                            ExitCode = $FinalExitCode
                            ExitCodeHex = ('0x{0:X8}' -f $FinalExitCode)
                            StillInstalled = $StillInstalled
                        }
                    }
                    finally {
                        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
                    }
                }

                if (($WusaResult.ExitCode -in @(0,3010,2359302,-2145124329)) -or (-not $WusaResult.StillInstalled)) {
                    $Output.Add([pscustomobject]@{
                        Ticket      = $TicketNumber
                        Server      = $ServerName
                        KB          = $KbValue
                        Description = [string]$Fix.Description
                        InstalledOn = $InstalledOn
                        Status      = "SUCCESS"
                        Method      = "WUSA"
                        Criteria    = $Criteria
                        Error       = ""
                    })
                    $Succeeded = $true
                }
                else {
                    $LastError = "WUSA uninstall failed (exit code $($WusaResult.ExitCode) / $($WusaResult.ExitCodeHex)); KB still installed: $($WusaResult.StillInstalled)"
                }
            }
            catch {
                $LastError = $_.Exception.Message
            }

            if ($Succeeded) {
                continue
            }

            $MatchingPackages = @($PackageMap | Where-Object { $_.PackageName -match [regex]::Escape($KbValue) })
            if ($MatchingPackages.Count -eq 0 -and $null -ne $FixInstalledDate) {
                $MatchingPackages = @(
                    $PackageMap |
                    Where-Object {
                        $PackageInstallDate = $null
                        try {
                            if ($_.InstallTime) {
                                $PackageInstallDate = ([datetime]$_.InstallTime).Date
                            }
                        }
                        catch {
                            $PackageInstallDate = $null
                        }

                        $PackageInstallDate -eq $FixInstalledDate -and (
                            $_.PackageName -match 'Package_for_' -or
                            $_.PackageName -match 'KB\d{6,8}' -or
                            [string]$_.ReleaseType -match 'Security Update|Update|Hotfix|LCU|Cumulative'
                        )
                    } |
                    Sort-Object @(
                        @{ Expression = {
                            if ($_.PackageName -match 'Package_for_RollupFix') { 0 }
                            elseif ($_.PackageName -match 'Package_for_LCU') { 1 }
                            elseif ($_.PackageName -match 'Package_for_KB') { 2 }
                            elseif ([string]$_.ReleaseType -match 'Cumulative|Security Update') { 3 }
                            elseif ([string]$_.ReleaseType -match 'Update|Hotfix|LCU') { 4 }
                            else { 5 }
                        } },
                        @{ Expression = { $_.InstallTime }; Descending = $true }
                    )
                )
            }

            if ($MatchingPackages.Count -eq 0) {
                $Output.Add([pscustomobject]@{
                    Ticket      = $TicketNumber
                    Server      = $ServerName
                    KB          = $KbValue
                    Description = [string]$Fix.Description
                    InstalledOn = $InstalledOn
                    Status      = "FAILED"
                    Method      = "WUSA"
                    Criteria    = $Criteria
                    Error       = if ($LastError) { "$LastError; DISM package not found for fallback by KB or install date." } else { "DISM package not found for fallback by KB or install date." }
                })
                continue
            }

            foreach ($Package in $MatchingPackages) {
                $PackageName = [string]$Package.PackageName
                if ($PackageName -match "ServicingStack") {
                    $Output.Add([pscustomobject]@{
                        Ticket      = $TicketNumber
                        Server      = $ServerName
                        KB          = $KbValue
                        Description = [string]$Fix.Description
                        InstalledOn = $InstalledOn
                        Status      = "SKIPPED"
                        Method      = "DISM"
                        Criteria    = $Criteria
                        Error       = "Servicing Stack package skipped."
                    })
                    $Succeeded = $true
                    break
                }

                try {
                    $DismResult = Invoke-Command -ComputerName $ServerName -Credential $Cred -ErrorAction Stop -ScriptBlock {
                        $KbId = $using:KbValue
                        $TaskName = "EnterprisePatchManager_Dism_{0}" -f ([guid]::NewGuid().ToString('N'))
                        $DismPath = Join-Path $env:SystemRoot "System32\dism.exe"
                        $TaskAction = New-ScheduledTaskAction -Execute $DismPath -Argument "/online /remove-package /packagename:$using:PackageName /quiet /norestart"
                        $TaskPrincipal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
                        $TaskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -StartWhenAvailable -DontStopIfGoingOnBatteries

                        try {
                            Register-ScheduledTask -TaskName $TaskName -Action $TaskAction -Principal $TaskPrincipal -Settings $TaskSettings -Force | Out-Null
                            Start-ScheduledTask -TaskName $TaskName

                            $LastTaskResult = $null
                            for ($Attempt = 0; $Attempt -lt 72; $Attempt++) {
                                Start-Sleep -Seconds 5
                                $TaskState = (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue).State
                                $TaskInfo = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
                                if ($null -eq $TaskInfo -or $null -eq $TaskState) {
                                    break
                                }

                                $LastTaskResult = [uint32]$TaskInfo.LastTaskResult
                                if ($TaskState -ne 'Running' -and $TaskInfo.LastRunTime -gt [datetime]::MinValue) {
                                    break
                                }
                            }

                            $StillInstalled = $null -ne (Get-HotFix -Id $KbId -ErrorAction SilentlyContinue)
                            $FinalExitCode = if ($null -ne $LastTaskResult) { $LastTaskResult } else { [uint32]0 }
                            [pscustomobject]@{
                                ExitCode = $FinalExitCode
                                ExitCodeHex = ('0x{0:X8}' -f $FinalExitCode)
                                StillInstalled = $StillInstalled
                            }
                        }
                        finally {
                            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
                        }
                    }

                    if (($DismResult.ExitCode -in @(0,3010)) -or (-not $DismResult.StillInstalled)) {
                        $Output.Add([pscustomobject]@{
                            Ticket      = $TicketNumber
                            Server      = $ServerName
                            KB          = $KbValue
                            Description = [string]$Fix.Description
                            InstalledOn = $InstalledOn
                            Status      = "SUCCESS"
                            Method      = "DISM"
                            Criteria    = $Criteria
                            Error       = if ($LastError) { "WUSA fallback used. Initial error: $LastError" } else { "" }
                        })
                        $Succeeded = $true
                        break
                    }

                    $LastError = if ($LastError) {
                        "$LastError; DISM remove-package failed (exit code $($DismResult.ExitCode) / $($DismResult.ExitCodeHex)); KB still installed: $($DismResult.StillInstalled)"
                    }
                    else {
                        "DISM remove-package failed (exit code $($DismResult.ExitCode) / $($DismResult.ExitCodeHex)); KB still installed: $($DismResult.StillInstalled)"
                    }
                }
                catch {
                    $LastError = if ($LastError) { "$LastError; $($_.Exception.Message)" } else { $_.Exception.Message }
                }
            }

            if (-not $Succeeded) {
                $Output.Add([pscustomobject]@{
                    Ticket      = $TicketNumber
                    Server      = $ServerName
                    KB          = $KbValue
                    Description = [string]$Fix.Description
                    InstalledOn = $InstalledOn
                    Status      = "FAILED"
                    Method      = "WUSA/DISM"
                    Criteria    = $Criteria
                    Error       = $LastError
                })
            }
        }
    }
    catch {
        $Output.Add([pscustomobject]@{
            Ticket      = $TicketNumber
            Server      = $ServerName
            KB          = if ($KBs -and $KBs.Count -gt 0) { $KBs -join "," } else { "" }
            Description = "Connection or remote command failure."
            InstalledOn = ""
            Status      = "ERROR"
            Method      = "CONNECT"
            Criteria    = if ($Mode -eq "VIEW") { "VIEW" } elseif ($KBs -and $KBs.Count -gt 0) { "KB" } else { "DATE: $($SelectedDate.ToString('yyyy-MM-dd'))" }
            Error       = $_.Exception.Message
        })
    }

    return $Output
}

function Start-Parallel {
    param(
        [string[]]$Servers,
        [string[]]$KBs,
        [string]$Mode,
        [datetime]$SelectedDate,
        [pscredential]$Cred,
        [string]$Domain,
        [string]$TicketNumber = "",
        [scriptblock]$OnProgress,
        [string]$ActivityName = "Processing"
    )

    $Throttle = 5
    $Pool = [runspacefactory]::CreateRunspacePool(1,$Throttle)
    $Pool.Open()

    $Jobs = @()

    foreach ($S in $Servers) {
        $ServerName = $S.Trim()
        if (-not $ServerName) {
            continue
        }

        $PS = [powershell]::Create()
        $PS.RunspacePool = $Pool
        [void]$PS.AddScript(${function:Process-Server}.ToString()).
            AddArgument($ServerName).
            AddArgument($KBs).
            AddArgument($Cred).
            AddArgument($Domain).
            AddArgument($Mode).
            AddArgument($SelectedDate).
            AddArgument($TicketNumber)

        $Jobs += [pscustomobject]@{
            Server = $ServerName
            PS = $PS
            Handle = $PS.BeginInvoke()
        }
    }

    $AllResults = New-Object System.Collections.Generic.List[object]
    $TotalJobs = $Jobs.Count
    $CompletedJobs = 0

    if ($OnProgress) {
        & $OnProgress $CompletedJobs $TotalJobs $ActivityName
    }

    $PendingJobs = New-Object System.Collections.ArrayList
    [void]$PendingJobs.AddRange($Jobs)

    while ($PendingJobs.Count -gt 0) {
        for ($Index = $PendingJobs.Count - 1; $Index -ge 0; $Index--) {
            $Job = $PendingJobs[$Index]
            if (-not $Job.Handle.IsCompleted) {
                continue
            }

            try {
                $Result = $Job.PS.EndInvoke($Job.Handle)
                foreach ($Item in $Result) {
                    [void]$AllResults.Add($Item)
                }
            }
            finally {
                $Job.PS.Dispose()
            }

            $CompletedJobs++
            if ($OnProgress) {
                & $OnProgress $CompletedJobs $TotalJobs $ActivityName
            }

            [void]$PendingJobs.RemoveAt($Index)
        }

        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 200
    }

    $Pool.Close()
    $Pool.Dispose()

    return $AllResults
}

# ---------------- Button Actions ----------------
$BtnCred.Add_Click({
    $Script:StoredCreds = Get-Credential
    if ($Script:StoredCreds) {
        Write-UI "Credentials stored for $($Script:StoredCreds.UserName)"
    }
})

$BtnUninstall.Add_Click({
    if (-not $Script:StoredCreds) {
        Show-Message "Please set credentials before starting."
        return
    }

    $Script:AuthorizedTicket = ""

    $Servers = @($TxtServers.Text -split "[,`r`n]" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($Servers.Count -eq 0) {
        Show-Message "Please enter at least one server name."
        return
    }

    $KBs = @($TxtKB.Text -split "[,`r`n]" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $SelectedDate = $DatePicker.Value.Date
    $ModeText = if ($KBs.Count -gt 0) { "KB mode: $($KBs -join ', ')" } else { "Date mode: $($SelectedDate.ToString('yyyy-MM-dd'))" }
    $SelectedDomain = Get-SelectedDomain

    try {
        $TicketNumber = Get-NormalizedTicketNumber -TicketNumber $TxtTicket.Text
    }
    catch {
        Write-UI ("Blocked uninstall. Invalid ServiceNow ticket format: {0}. {1}" -f $TxtTicket.Text.Trim(), $_.Exception.Message)
        Show-Message $_.Exception.Message
        return
    }

    if (-not $TicketNumber) {
        Write-UI "Blocked uninstall. No ServiceNow INC or CRQ ticket was entered."
        Show-Message "Please enter a ServiceNow INC or CRQ ticket number before uninstalling."
        return
    }

    try {
        Write-UI "Validating ServiceNow ticket $TicketNumber..."
        $TicketValidation = Test-ServiceNowTicket -TicketNumber $TicketNumber
    }
    catch {
        Write-UI $_.Exception.Message
        Show-Message $_.Exception.Message
        return
    }

    if (-not $TicketValidation.Exists) {
        $BlockMessage = "$($TicketValidation.BlockReason) Uninstall has been blocked."
        Write-UI $BlockMessage
        Show-Message $BlockMessage
        return
    }

    if (-not $TicketValidation.IsAllowed) {
        $BlockMessage = "$($TicketValidation.BlockReason) Uninstall has been blocked."
        Write-UI $BlockMessage
        Show-Message $BlockMessage
        return
    }

    $Script:AuthorizedTicket = $TicketValidation.Ticket
    Write-UI ("ServiceNow ticket authorized: {0} (table: {1}; state: {2})" -f $TicketValidation.Ticket, $TicketValidation.Table, $(if ($TicketValidation.State) { $TicketValidation.State } else { "unknown" }))

    try {
        Set-UiBusy -IsBusy $true -Activity "Uninstall"
        Write-UI "Starting parallel uninstall ($ModeText) under ticket $($Script:AuthorizedTicket)..."
        Set-Progress -Completed 0 -Total $Servers.Count -Activity "Uninstall"

        $Script:Results = @(
            Start-Parallel -Servers $Servers -KBs $KBs -Mode "UNINSTALL" -SelectedDate $SelectedDate -Cred $Script:StoredCreds -Domain $SelectedDomain -TicketNumber $Script:AuthorizedTicket -OnProgress ${function:Set-Progress} -ActivityName "Uninstall" |
            Sort-Object Server, KB
        )

        if ($Script:Results.Count -gt 0) {
            $Script:Results | Export-Csv -Path $CsvReport -NoTypeInformation
            New-HtmlReport -Rows $Script:Results -Path $HtmlReport -TicketNumber $Script:AuthorizedTicket

            Write-UI "Uninstall CSV exported: $CsvReport"
            Write-UI "HTML report exported: $HtmlReport"

            foreach ($Row in $Script:Results) {
                $BaseLine = ("{0} | {1} | {2} | {3} | {4} | {5}" -f $Row.Ticket, $Row.Server, $Row.KB, $Row.Status, $Row.Method, $Row.Criteria)
                if ($Row.Status -in @("FAILED","ERROR") -and $Row.Error) {
                    Write-UI ("{0} | {1}" -f $BaseLine, $Row.Error)
                }
                else {
                    Write-UI $BaseLine
                }
            }
        }
        else {
            New-HtmlReport -Rows @() -Path $HtmlReport -TicketNumber $Script:AuthorizedTicket
            Write-UI "No uninstall results were returned."
        }

        Set-Progress -Completed $Servers.Count -Total $Servers.Count -Activity "Uninstall"
    }
    finally {
        Set-UiBusy -IsBusy $false
    }
})

$BtnView.Add_Click({
    if (-not $Script:StoredCreds) {
        Show-Message "Please set credentials before starting."
        return
    }

    $Servers = @($TxtServers.Text -split "[,`r`n]" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($Servers.Count -eq 0) {
        Show-Message "Please enter at least one server name."
        return
    }

    $SelectedDomain = Get-SelectedDomain

    try {
        Set-UiBusy -IsBusy $true -Activity "View"
        Write-UI "Collecting installed updates..."
        Set-Progress -Completed 0 -Total $Servers.Count -Activity "View"

        $Script:Installed = @(
            Start-Parallel -Servers $Servers -KBs @() -Mode "VIEW" -SelectedDate $DatePicker.Value.Date -Cred $Script:StoredCreds -Domain $SelectedDomain -TicketNumber "" -OnProgress ${function:Set-Progress} -ActivityName "View" |
            Sort-Object Server, InstalledOn, KB
        )

        if ($Script:Installed.Count -gt 0) {
            $Script:Installed | Export-Csv -Path $InstalledCsv -NoTypeInformation
            Write-UI "Installed updates CSV exported: $InstalledCsv"

            foreach ($Row in $Script:Installed) {
                Write-UI ("{0} | {1} | {2} | {3}" -f $Row.Server, $Row.KB, $Row.Description, $Row.InstalledOn)
            }
        }
        else {
            Write-UI "No installed updates were returned."
        }

        Set-Progress -Completed $Servers.Count -Total $Servers.Count -Activity "View"
    }
    finally {
        Set-UiBusy -IsBusy $false
    }
})

$BtnClear.Add_Click({
    $TxtOutput.Clear()
    Set-Progress -Completed 0 -Total 0 -Activity "Idle"
})

$Form.Add_FormClosed({
    if ($Script:Results.Count -gt 0) {
        New-HtmlReport -Rows $Script:Results -Path $HtmlReport -TicketNumber $Script:AuthorizedTicket
    }
})

# ---------------- Run ----------------
[void]$Form.ShowDialog()