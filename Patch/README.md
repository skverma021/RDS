# Windows Patch Inventory and Uninstall (Ansible)

An Ansible replacement for the interactive `Enterprise-Patch-Manager.ps1`. It follows the RDS project layout and its PSRP-first / WinRM-NTLM fallback, environment-specific AAP credentials, `job_templates.yml`, and `feature_promotion.yml` conventions.

## Project structure

```text
Patch/
├── feature_promotion.yml
├── inventory.ini.example
├── job_templates.yml
├── playbook.yml
├── README.md
└── roles/
    ├── Patch-Uninstallation/
    │   ├── defaults/main.yml
    │   └── tasks/
    │       ├── main.yml
    │       ├── precheck.yml
    │       ├── uninstall.yml
    │       └── eventlog.yml
    └── vars/
        ├── ntlm.yml
        └── psrp.yml
```

## Included workflows

- **Inventory mode:** `patch_action: inventory` reports installed Windows hotfixes without changing the target.
- **Uninstall by KB or install date:** use `patch_uninstall_mode: kb` with `patch_kbs`, or `patch_uninstall_mode: date` with `patch_install_date` in `YYYY-MM-DD` format.
- **WUSA with DISM fallback:** each removal checks the KB afterward. DISM package matching uses the KB first and the matching update install date as a fallback. Servicing Stack packages are deliberately skipped.
- **ServiceNow authorization:** by default, uninstall requires an existing INC/CRQ ticket in an allowed state. The API credentials must be injected into the AAP execution environment as `SNOW_INSTANCE_URL`, `SNOW_USERNAME`, and `SNOW_PASSWORD`; secrets are never template extra vars or job output. Ticket validation can be disabled only by setting `patch_snow_validation_enabled: false` where organizational policy permits.
- **Reboot governance:** a pre-existing pending reboot blocks uninstall by default. A reboot required by the removal is reported, not performed, unless `patch_auto_reboot: true` is explicitly supplied. `patch_ignore_pending_reboot` is an explicit override for the pre-flight check.
- **Parallel multi-host execution:** Ansible runs against the launch limit/inventory, with a configurable `patch_batch_size` and AAP `forks`; the templates use 100 forks and keep automatic reboot off.
- **Auditing and reporting:** each uninstall writes a Windows Application event and `C:\IPE\Logs\Patch_Uninstall.log`. A consolidated per-host dashboard is printed and detailed host/update results and counts are published to AAP/AWX Job Artifacts.

### Windows Event IDs

| Event ID | Level | Meaning |
| --- | --- | --- |
| 7301 | Information | Uninstall completed |
| 7302 | Information | Inventory operation (reserved) |
| 7303 | Warning | Removal needs a reboot |
| 7304 | Error | Operation failed |
| 7305 | Warning | No update matched the selection |

## AAP/AWX launch

1. Add/sync the `Patch/` directory as an AAP/AWX Project and apply `job_templates.yml` using the same template-management process as `RDS-Role`.
2. Select the QA-ENT, AD-ENT, or DEV-ENT template. Use **Limit** to target one or more servers or a group, and use **Variables** to choose inventory or uninstall.
3. Inventory installed updates (read-only):

   ```yaml
   patch_action: inventory
   ```

4. Uninstall specific updates:

   ```yaml
   patch_action: uninstall
   patch_uninstall_mode: kb
   patch_kbs:
     - KB5031234
     - 5035678
   patch_change_ticket: CRQ12345678
   patch_auto_reboot: false
   ```

5. Or select updates installed on a date:

   ```yaml
   patch_action: uninstall
   patch_uninstall_mode: date
   patch_install_date: "2026-12-27"
   patch_change_ticket: INC12345678
   ```

Review the per-host dashboard and `patch_dashboard_summary` Job Artifact. `SUCCESS_REBOOT_REQUIRED` means removal reported success but the host still needs a reboot to complete it.

## Optional launch variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `patch_action` | `uninstall` | `inventory` (read-only) or `uninstall` |
| `patch_uninstall_mode` | `kb` | `kb` or `date` |
| `patch_kbs` | `[]` | One or more KB IDs, with or without the `KB` prefix |
| `patch_install_date` | empty | Required for date mode; `YYYY-MM-DD` |
| `patch_change_ticket` | empty | Required INC/CRQ for uninstall when ticket validation is enabled |
| `patch_auto_reboot` | `false` | Reboot only after successful removal reports it is required |
| `patch_ignore_pending_reboot` | `false` | Explicitly bypass the pending-reboot precheck |
| `patch_batch_size` | `100%` | Ansible serial batch size, such as `5` or `25%` |
| `patch_snow_validation_enabled` | `true` | Enforce ServiceNow authorization |
| `patch_snow_validate_certs` | `true` | Validate the ServiceNow TLS certificate |

Use the execution-environment credential store to provide ServiceNow secrets. Do not enter `SNOW_PASSWORD` as a survey or plain-text extra variable. For production, configure certificate validation and keep `patch_snow_validate_certs: true`.

## CLI example

```powershell
ansible-playbook -i inventory.ini.example playbook.yml -l win-server-01.example.com `
  -e '{"patch_action":"uninstall","patch_uninstall_mode":"kb","patch_kbs":["KB5031234"],"patch_change_ticket":"CRQ12345678"}'
```

The PowerShell GUI is retained for reference during migration; the Ansible playbook and job templates are the supported multi-host path going forward.
...
