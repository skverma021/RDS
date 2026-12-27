# OpenSSH Server for Windows Server (Ansible)

An AAP/AWX-ready Ansible project to install or enable the in-box OpenSSH Server on Windows Server 2019, 2022, and 2025. It follows the repository's PSRP-first / WinRM-NTLM fallback, job-template, audit-event, and dashboard conventions.

## Offline installation requirements

- **Windows Server 2025:** Microsoft documents OpenSSH Server as installed by default. This project checks the capability, then enables `sshd` and the Windows Firewall rule. If the capability is absent, it requires the source below.
- **Windows Server 2019/2022:** If `OpenSSH.Server~~~~0.0.1.0` is not already installed, stage the matching Windows Server **Features on Demand (FoD)** source on each target server. A base installation ISO might not contain optional capability payloads; use installation media that includes this capability and matches the server release/language. Mount the media or copy its payload to the target.
- The source path is a **path on the Windows target**, not the Ansible controller or execution environment. Set `openssh_fod_source` to the mounted media or directory containing the capability CAB payload. For example, set it to `D:\` if the appropriate FoD media is mounted as `D:`.
- Capability installation uses `Add-WindowsCapability -Online ... -Source <path> -LimitAccess`. `-LimitAccess` prevents fallback to Windows Update/WSUS, so missing or mismatched media fails explicitly rather than attempting an internet download.
- The Ansible execution environment must already have the `ansible.windows` collection installed (see `collections/requirements.yml`). No packages are downloaded by the managed servers.

For manual verification on a server:

```powershell
Get-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0'
```

Official Microsoft instructions: [Get started with OpenSSH Server for Windows](https://learn.microsoft.com/windows-server/administration/openssh/openssh_install_firstuse).

## What the playbook does

- Supports Windows Server 2019, 2022, and 2025; rejects other operating systems.
- Installs the OpenSSH Server capability from explicit local FoD media when it is absent. It never uses an internet source.
- Configures `sshd` to start automatically and starts it.
- Ensures the `OpenSSH-Server-In-TCP` Windows Firewall rule is enabled for TCP port 22.
- Does not change `sshd_config`, authentication policy, Windows account access, network firewalls, or upstream ACLs. Review and apply your organization's SSH authentication and access controls separately.
- Reports and logs per-host outcomes to the AAP/AWX job output and artifacts, Windows Application log, and `C:\IPE\Logs\OpenSSH_configuration.log`.
- Does not reboot by default. If capability installation requests a restart, it reports `SUCCESS_REBOOT_REQUIRED`; set `openssh_auto_reboot: true` only when approved.

Event IDs use the `OpenSSH-Automation` source in the Application log:

| Event ID | Level | Meaning |
| --- | --- | --- |
| 7401 | Information | OpenSSH installed/enabled |
| 7402 | Information | Already installed and configured |
| 7403 | Error | Pre-check or operation failed |
| 7404 | Warning | Installation succeeded but reboot is pending |

## AAP/AWX launch

1. Add/sync the `OpenSSH/` directory as an AAP/AWX project and apply `job_templates.yml`.
2. Select the QA-ENT, AD-ENT, or DEV-ENT template. Use **Limit** to choose target servers.
3. If any target needs installation, provide the same target-side FoD source path in job variables:

   ```yaml
   openssh_fod_source: 'D:\'
   openssh_auto_reboot: false
   openssh_batch_size: "100%"
   ```

4. Ensure the mounted ISO/copy is accessible at that path on each selected server before launch. If every server already has the capability (including default Server 2025 installations), `openssh_fod_source` can be omitted.
5. Review the `OPENSSH SERVER DASHBOARD` and `openssh_dashboard_summary` job artifact.

## CLI

```powershell
ansible-playbook -i inventory.ini.example playbook.yml -l win-server-01.example.com `
  -e 'openssh_fod_source=D:\'
```

The Windows hosts must be reachable over the configured PSRP/WinRM connection, with credentials authorized to administer Windows services, optional capabilities, and firewall rules.
...
