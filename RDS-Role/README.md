# RDS Role Installation & Audit Automation Template

Enterprise-ready Ansible Job Template for installing and auditing Remote Desktop Services (RDS) roles on **single or multiple Windows Servers**, aligned with IMP AAP/AWX repository standards (`PSRP` + `NTLM` fallback, `job_templates.yml`, `feature_promotion.yml`, Windows Event Viewer auditing, and consolidated template dashboard reporting).

---

## Project Structure

```text
RDS-Role/
├── feature_promotion.yml
├── inventory.ini.example
├── job_templates.yml
├── playbook.yml
├── README.md
└── roles/
    ├── RDS-Configuration/
    │   ├── defaults/
    │   │   └── main.yml        # Configurable inputs (features, reboot policy, Event IDs)
    │   ├── tasks/
    │   │   ├── main.yml        # Block/rescue orchestration
    │   │   ├── precheck.yml    # OS validation, pending reboot check, feature check
    │   │   ├── install.yml     # Idempotent win_feature install, conditional reboot, verification
    │   │   └── eventlog.yml    # Windows Event Viewer + C:\IPE\Logs\RDS_configuration.log
    │   └── vars/
    │       └── main.yml        # Static role metadata
    └── vars/
        ├── ntlm.yml            # WinRM NTLM fallback connection settings
        └── psrp.yml            # PSRP connection settings (default)
```

## Key Features
1. **Single or Multiple Server Support:** Target one host, a comma-separated list, or an inventory group via AAP/AWX `Limit` (`ask_limit_on_launch: true`) or `-l`. Supports rolling batches via `rds_batch_size` (e.g., `5` or `25%`).
2. **Pre-Flight Safety Checks:** Blocks non-Windows-Server targets, validates that requested RDS feature names exist on the target OS, and detects pre-existing pending reboots before making changes.
3. **Controlled Reboot Governance:** `rds_auto_reboot` defaults to `false` to protect production change windows. When a restart is required and auto-reboot is disabled, the host is flagged as `SUCCESS_REBOOT_REQUIRED` with Warning Event ID `7204`.
4. **Windows Event Viewer & Local File Auditing:** Automatically registers Event Source `RDS-Automation` in the `Application` log and writes local audit entries to `C:\IPE\Logs\RDS_configuration.log`.
5. **AAP / AWX Dashboard Visibility:**
   - Prints a consolidated `RDS Role Installation Dashboard` in Job Output showing every targeted host (including `UNREACHABLE` hosts).
   - Publishes structured `rds_dashboard_summary` and `rds_dashboard_counts` into `Job Artifacts` via `set_stats`.
   - Fails hosts cleanly at the end of the play so AAP/AWX job badges accurately reflect failed servers without aborting healthy servers mid-run.

## Standardized Windows Event IDs
- Event Log: `Application`
- Event Source: `RDS-Automation`
- Local Log File: `C:\IPE\Logs\RDS_configuration.log`

| Event ID | Level | Status | Meaning |
| --- | --- | --- | --- |
| 7201 | Information | SUCCESS | RDS feature(s) installed successfully (and rebooted if permitted) |
| 7202 | Information | ALREADY_COMPLIANT | Requested RDS feature(s) were already installed (no change) |
| 7203 | Error | FAILED | Pre-check or installation error (includes failed task and error message) |
| 7204 | Warning | SUCCESS_REBOOT_REQUIRED | RDS feature(s) installed, but reboot is pending (`rds_auto_reboot: false`) |

### Verify Event IDs via PowerShell
```powershell
Get-WinEvent -FilterHashtable @{
    LogName      = 'Application'
    ProviderName = 'RDS-Automation'
    Id           = 7201, 7202, 7203, 7204
} -MaxEvents 10 | Format-Table TimeCreated, Id, LevelDisplayName, Message -Wrap
```

## Running in AAP / AWX / Tower
1. Push the contents of `RDS-Role/` to your Git repository.
2. Sync the Project in AAP/AWX (or let your pipeline apply `job_templates.yml` for `QA-ENT`, `AD-ENT`, and `DEV ENT`).
3. Launch the template:
   - Limit: Enter a single hostname (`SRV01`), multiple hostnames (`SRV01,SRV02,SRV03`), or an inventory group.
   - Extra Variables (optional overrides):
```yaml
rds_windows_feature:
  - RDS-RD-Server
  - RDS-Licensing
rds_include_management_tools: true
rds_auto_reboot: false
rds_batch_size: "100%"
```
4. Review the `RDS ROLE INSTALLATION DASHBOARD` in the Job Output and the `Artifacts` tab in the AAP/AWX Job Details view.

### Optional AAP Survey Variables
| Variable | Type | Default | Example Values |
| --- | --- | --- | --- |
| `rds_windows_feature` | Multiple Choice (Multi-select) | `RDS-RD-Server` | `RDS-RD-Server`, `RDS-Licensing`, `RDS-Connection-Broker`, `RDS-Web-Access`, `RDS-Gateway`, `RDS-Licensing-UI` |
| `rds_auto_reboot` | Multiple Choice (Single-select) | `false` | `false`, `true` |
| `rds_include_management_tools` | Multiple Choice (Single-select) | `true` | `true`, `false` |
| `rds_ignore_pending_reboot` | Multiple Choice (Single-select) | `false` | `false`, `true` |
| `rds_batch_size` | Text | `100%` | `100%`, `25%`, `5` |

## Running via CLI (Optional Testing)
```bash
# Single server
ansible-playbook -i inventory.ini.example playbook.yml -l win-rds-01.example.com

# Multiple servers with auto-reboot enabled
ansible-playbook -i inventory.ini.example playbook.yml -l "win-rds-01.example.com,win-rds-02.example.com" -e "rds_auto_reboot=true"
```
