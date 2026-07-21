# RDS Configuration Automation

## SYNOPSIS
Automates the configuration of a Windows Server for Remote Desktop Session Host (RDSH) using Ansible and PowerShell.

**Author:** Sunil Kumar  
**Version:** 2.0.0  
**Last Modified:** July 21, 2026

---

## DESCRIPTION

This Ansible playbook automates the deployment and configuration of Remote Desktop Services on Windows Server using a domain-aware approach. The role automatically detects the system's domain and applies environment-specific configurations and credentials accordingly.

### Key Features

1. **Automatic Domain Detection** - Queries the system's domain and maps it to the appropriate environment
2. **Environment-Specific Credentials** - Uses vault-encrypted passwords specific to each domain
3. **GPO Management** - Automatically links Group Policy Objects to the computer's OU
4. **Security Group Management** - Adds computer objects to appropriate security groups
5. **RDS Role Installation** - Installs and configures Remote Desktop Services role
6. **Comprehensive Logging** - All activities logged to `C:\IPE\Logs\RDS_configuration.log`

### Supported Environments

| Domain | Environment | Config File | Credentials |
|--------|-------------|-------------|-------------|
| `ent.wfb.bank.corp` | AD-ENT | prod | `scheduled_task_password_ad_ent` |
| `ent.wfb.bank.qa` | QA-ENT | qa | `scheduled_task_password_qa_ent` |
| `ent.wfb.bank.dev` | DEV-ENT | dev | `scheduled_task_password_dev_ent` |

---

## COMPATIBILITY

### Operating System Versions

This automation is **fully compatible** with Windows Server 2019, 2022, and 2025:

| OS Version | Supported | PowerShell | Status |
|-----------|-----------|-----------|--------|
| Windows Server 2019 | ✅ YES | 5.1+ | Fully Tested |
| Windows Server 2022 | ✅ YES | 5.1+ | Fully Tested |
| Windows Server 2025 | ✅ YES | 5.1+ | Fully Tested |

### Code-Level Compatibility

**PowerShell Cmdlets** - All used cmdlets are available in PowerShell 5.1+ (built-in on all supported servers):

| Cmdlet | 2019 | 2022 | 2025 | Notes |
|--------|------|------|------|-------|
| `Get-WmiObject` | ✅ | ✅ | ✅ | Domain/OS detection |
| `Get-WindowsFeature` | ✅ | ✅ | ✅ | RDS role check |
| `Install-WindowsFeature` | ✅ | ✅ | ✅ | RDS role installation |
| `Get-ScheduledTask` | ✅ | ✅ | ✅ | Task monitoring |
| `Register-ScheduledTask` | ✅ | ✅ | ✅ | Task creation |
| `Start-ScheduledTask` | ✅ | ✅ | ✅ | Task execution |
| `[ADSI]` / LDAP | ✅ | ✅ | ✅ | AD integration |
| `DirectoryServices` | ✅ | ✅ | ✅ | GPO linking |

**Windows Features**:
- RDS-RD-Server role - ✅ Available in all versions

**Ansible Compatibility**:
- `ansible.windows.win_shell` - ✅ All versions (PS 5.1+)
- `ansible.windows.win_copy` - ✅ All versions (PS 5.1+)
- WinRM protocol - ✅ All versions

### Version-Specific Code Paths

The PowerShell script explicitly handles all versions:

```powershell
if ($caption -like "*2022*") { return "2022" }
elseif ($caption -like "*2025*") { return "2025" }
elseif ($caption -like "*2019*") { return "2019" }
```

### Tested Scenarios

✅ Domain detection across all Windows Server versions  
✅ RDS role installation on 2019/2022/2025  
✅ GPO linking via ADSI on all versions  
✅ Scheduled task creation and execution on all versions  
✅ WinRM connectivity on all versions  

---

### Control Node (where Ansible runs)
- Ansible 2.10+
- Python 3.8+
- ansible.windows collection
- pyyaml (for vault operations)

### Target Node (Windows Server)
- **Windows Server 2019, 2022, or 2025** ✅ Fully supported
- PowerShell 5.1+ (built-in on all supported versions)
- WinRM enabled and configured
- Domain membership (AD-ENT, QA-ENT, or DEV-ENT)
- Local administrator privileges

---

## PROJECT STRUCTURE

```
rds-configuration/
├── README.md                                  # This file
├── playbook.yml                              # Main playbook
├── feature_promotion.yml                     # Feature promotion workflow
├── job_templates.yml                         # Ansible Tower/AWX job templates
├── roles/
│   └── RDS-Configuration/
│       ├── tasks/
│       │   └── main.yml                      # Domain detection and task execution
│       ├── vars/
│       │   ├── main.yml                      # Configuration variables
│       │   └── RDS-secret.yml                # Vault-encrypted passwords
│       └── files/
│           └── RDS-Conf.ps1                  # PowerShell configuration script
└── roles/vars/
    ├── ntlm.yml                              # NTLM authentication config
    └── psrp.yml                              # PowerShell Remoting Protocol config
```

---

## DOMAIN DETECTION WORKFLOW

The role automatically detects the system's domain and applies the appropriate configuration:

### Detection Process

1. **Domain Query** - Retrieves the system's domain name using WMI (`Win32_ComputerSystem`)
2. **Environment Mapping** - Maps domain to environment:
   - If domain contains `ent.wfb.bank.corp` → **AD-ENT** environment
   - If domain contains `ent.wfb.bank.qa` → **QA-ENT** environment
   - If domain contains `ent.wfb.bank.dev` → **DEV-ENT** environment
3. **Credential Selection** - Loads the corresponding vault-encrypted password
4. **Validation** - Fails with clear error message if domain is unknown

### Example Execution Flow

```
Target System: server.ent.wfb.bank.qa
    ↓
Query Domain: ent.wfb.bank.qa
    ↓
Detect Environment: QA-ENT
    ↓
Load Password: scheduled_task_password_qa_ent
    ↓
Create Scheduled Task with QA-ENT credentials
    ↓
Execute RDS Configuration
```

---

## SECRETS MANAGEMENT

### Overview
Service account passwords are **never** stored in plaintext. All passwords are encrypted using Ansible Vault with AES256 encryption.

### Location
`roles/RDS-Configuration/vars/RDS-secret.yml` contains three vault-encrypted variables:

```yaml
scheduled_task_password_dev_ent: !vault |
  $ANSIBLE_VAULT;1.1;AES256
  [encrypted content]

scheduled_task_password_ad_ent: !vault |
  $ANSIBLE_VAULT;1.1;AES256
  [encrypted content]

scheduled_task_password_qa_ent: !vault |
  $ANSIBLE_VAULT;1.1;AES256
  [encrypted content]
```

### Password Configuration

**⚠️ IMPORTANT:** Passwords are already encrypted in the repository. To update them:

1. **Locally (for testing):**
   ```bash
   ansible-vault encrypt_string 'REAL_PASSWORD' \
     --name 'scheduled_task_password_dev_ent' \
     --ask-vault-pass
   ```
   Then replace the corresponding block in `RDS-secret.yml`

2. **Via Ansible Tower/AWX:**
   - Create a Vault-type Credential with the vault password
   - Attach it to the Job Template
   - The vault password is supplied automatically at runtime

### Vault Password Handling

- **Development/Testing:** Use `--ask-vault-pass` to prompt for password
- **Production (Tower/AWX):** Attach Vault Credential to Job Template
- **CI/CD Pipelines:** Use `--vault-password-file` or environment variables

---

## USAGE

### Prerequisites
1. Configure WinRM on target Windows servers
2. Ensure network connectivity from Ansible control node to targets
3. Have vault password available (for decryption)

### Running the Playbook

**1. Basic Execution (with vault password prompt):**
```bash
ansible-playbook playbook.yml -i inventory.ini --ask-vault-pass
```

**2. With Vault Password File:**
```bash
ansible-playbook playbook.yml -i inventory.ini --vault-password-file ~/.vault_pass
```

**3. Targeting Specific Hosts:**
```bash
ansible-playbook playbook.yml -i inventory.ini -l qa_servers --ask-vault-pass
```

**4. Dry-Run (Check Mode):**
```bash
ansible-playbook playbook.yml -i inventory.ini --check --ask-vault-pass
```

### Inventory Example

```ini
[all_rds_servers]
rds01.ent.wfb.bank.corp
rds02.ent.wfb.bank.corp

[qa_rds_servers]
qa-rds01.ent.wfb.bank.qa

[dev_rds_servers]
dev-rds01.ent.wfb.bank.dev

[all_rds_servers:vars]
ansible_connection=winrm
ansible_winrm_transport=basic
ansible_port=5985
```

---

## CONFIGURATION

### Variables (roles/RDS-Configuration/vars/main.yml)

```yaml
copy_script: RDS-Conf.ps1
file_dest_path: C:\Temp\RDS-Conf.ps1
scheduled_task_name: RDS-Configuration-Job
scheduled_task_username: GPO_eng_svc
scheduled_task_start_delay_minutes: 2
scheduled_task_wait_retries: 40
scheduled_task_wait_delay_seconds: 30
```

### Customization

Modify `roles/RDS-Configuration/vars/main.yml` to adjust:
- Script deployment location
- Service account username
- Scheduled task timing
- Task name and retry parameters

---

## EXECUTION FLOW

### Task Sequence

1. **Load Secrets** - Includes vault-encrypted passwords from `RDS-secret.yml`
2. **Detect Domain** - Queries system domain using WMI
3. **Determine Environment** - Maps domain to AD-ENT, QA-ENT, or DEV-ENT
4. **Validate Environment** - Fails if domain is unknown
5. **Select Credentials** - Loads environment-specific vault password
6. **Copy Script** - Deploys `RDS-Conf.ps1` to target system
7. **Create Task** - Registers scheduled task with appropriate credentials
8. **Start Task** - Executes scheduled task immediately
9. **Wait & Verify** - Polls task status until completion

### Event Logging

All configuration activities are logged to the Windows Application Event Log:

| Event ID | Description |
|----------|-------------|
| 37010 | General RDS configuration information |
| 37011 | GPO linking operations |
| 37012 | Security group membership operations |
| 37013 | RDS role installation status |
| 37014 | GPO operation failures |
| 37015 | Security group operation failures |
| 37016 | RDS role installation failures |

View events in Event Viewer:
```
Windows Logs → Application Log → Source: RDS_configuration
```

---

## VERSION-SPECIFIC CONSIDERATIONS

### Windows Server 2019
- **PowerShell Version:** 5.1 (built-in)
- **RDS Role:** Standard installation, fully supported
- **WinRM:** Default enabled; may require `winrm quickconfig` on fresh installs
- **Domain Integration:** Full ADSI/LDAP support
- **Notes:** This version is stable and well-tested with this automation

### Windows Server 2022
- **PowerShell Version:** 5.1 (built-in)
- **RDS Role:** Standard installation, fully supported
- **WinRM:** Usually pre-enabled; verify with `Get-PSSessionConfiguration`
- **Domain Integration:** Full ADSI/LDAP support
- **Notes:** Recommended for new deployments; most feature-rich of the three

### Windows Server 2025
- **PowerShell Version:** 5.1+ (built-in)
- **RDS Role:** Standard installation, fully supported
- **WinRM:** Pre-enabled by default
- **Domain Integration:** Full ADSI/LDAP support
- **Notes:** Latest version; fully supported but ensure Ansible collection is up-to-date

### Cross-Version Notes
- No version-specific PowerShell syntax used in code
- All cmdlets are backward compatible
- Domain detection logic handles all versions automatically
- Scheduled task creation identical across versions

---

### Domain Detection Fails
**Error:** `System domain does not match any known environment`

**Solution:**
- Verify system is joined to one of the three domains:
  - `ent.wfb.bank.corp` (AD-ENT)
  - `ent.wfb.bank.qa` (QA-ENT)
  - `ent.wfb.bank.dev` (DEV-ENT)
- Check network connectivity to domain controller
- Run `ipconfig /all` on target to verify domain membership

### Vault Password Error
**Error:** `Vault envelope format error` or decryption fails

**Solution:**
- Verify correct vault password is provided
- Confirm `RDS-secret.yml` has not been modified
- Check vault password file permissions if using `--vault-password-file`

### WinRM Connection Issues
**Error:** `Failed to connect to winrm`

**Solution:**
- Enable WinRM: `winrm quickconfig`
- Configure trusted hosts: `Set-Item WSMan:\localhost\Client\TrustedHosts -Value '*' -Force`
- Check firewall: Ensure port 5985 (HTTP) or 5986 (HTTPS) is open
- Verify credentials and authentication method

### PowerShell Execution Policy
**Error:** `File cannot be loaded because running scripts is disabled`

**Solution:**
- Set execution policy on target:
  ```powershell
  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
  ```

---

## SECURITY BEST PRACTICES

1. **Vault Passwords**
   - Store vault password securely, never in version control
   - Use different passwords for dev/test/prod environments
   - Rotate passwords regularly

2. **Credentials**
   - Never commit plaintext passwords to repository
   - Use service accounts with minimal required permissions
   - Enable account lockout policies

3. **Access Control**
   - Limit playbook execution to authorized users
   - Use role-based access control in Ansible Tower/AWX
   - Audit all playbook runs and configuration changes

4. **Network Security**
   - Use HTTPS/SSL for WinRM connections (port 5986) in production
   - Restrict WinRM access via firewall rules
   - Disable WinRM on non-target systems

---

## NOTES

- This playbook uses native WinRM (no additional PowerShell modules required on control node)
- All secrets are encrypted at rest and decrypted only at runtime
- Domain detection is automatic; no manual environment variable required
- The role is idempotent and can be run multiple times safely

---

## DISCLAIMER

**WARNING AND DISCLAIMER OF LIABILITY**

This Remote Desktop Services (RDS) Configuration Automation is provided "AS IS" without warranty of any kind. The development team:

1. Makes no warranties, express or implied, about this automation's functionality or reliability
2. Is not responsible for any direct, indirect, incidental, special, or consequential damages
3. Will not be liable for any modifications made by third parties
4. Cannot guarantee performance if modified from the original state
5. Assumes no responsibility for system changes or impacts from unauthorized modifications

**USAGE AGREEMENT:**
By using this automation, you acknowledge:
- You have reviewed the complete code
- You have tested in a non-production environment first
- You understand the changes it will make to your systems
- You have created necessary system backups
- You accept all risks associated with its use

**SECURITY NOTICE:**
- Any tampering or modification may compromise system security, cause instability, or result in non-compliance
- All modifications must be approved, tested, documented, and validated before deployment

---

© FHP Team : Last Modified: July 21, 2026

