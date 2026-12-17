# Copy-OUStructure

A PowerShell tool that copies an Active Directory OU structure (including every nested OU) under new names, creates brand-new OUs from scratch, and can undo anything it created. Every run is logged for auditing.

![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
![License: MIT](https://img.shields.io/badge/License-MIT-green)
![Platform: Windows](https://img.shields.io/badge/Platform-Windows-lightgrey)

## Why this exists

Rebuilding an OU structure by hand is slow and easy to get wrong. Nested OUs take many clicks, delegated permissions are easy to miss, and nothing records what changed or how to reverse it. This script does the work with safety checks, a log of every command, and an undo.

## What it does

- **Copy** an OU and every nested OU under new names. You name each one.
- **Create** new OUs at the domain top level or inside one or several existing OUs, with nested OUs under each.
- **Undo** any run from its saved manifest.
- **Self-test** by building a temporary OU tree, copying it with the real code, verifying the copy check by check, then removing the test OUs.

### What is copied

- The OU containers themselves (the structure of the tree)
- Description, ManagedBy, address fields and other informational OU attributes
- The "Protect from accidental deletion" setting
- GPO links and Block Inheritance (skip with `-SkipGPLinks`)
- Delegated permissions: the explicit permission entries on each OU and its block inheritance setting (skip with `-SkipPermissions`)

### What is never copied

- Users, computers, groups, contacts, or any other objects inside the OUs. The script only creates OUs. It never reads, moves or copies other objects.
- Permissions the new OU simply inherits from its new parent
- Auditing entries (SACL) and the OU owner

## Safety rails

- All checks run before any change (module, domain controller, source OU, target, names, collisions).
- Preview any run with `-WhatIf`.
- Nothing is created until you review the plan and type `YES`.
- Every command and its result is logged.
- A verify step confirms what was created.
- Undo removes only OUs listed in the run's manifest, matched by ObjectGUID, deepest first, and only if the OU is empty. It never uses `-Recursive` and never forces a delete.
- If something fails, the script stops. It never retries a different way to force a change. Only transient connection errors are retried.

## Requirements

- Windows PowerShell 5.1 or later (PowerShell 7 on Windows also works)
- The ActiveDirectory module (RSAT)
- A domain-joined machine with line of sight to a writable domain controller (TCP 9389, AD Web Services)
- Rights to create OUs in the target, and to delete them for undo

## Quick start

1. Download `Copy-OUStructure.ps1` from this repository.
2. If needed, unblock the file: `Unblock-File .\Copy-OUStructure.ps1`
3. Open PowerShell as a user with the right AD permissions.
4. Run it:

```powershell
.\Copy-OUStructure.ps1
```

You get a menu:

```
[1] Copy an OU structure (with its nested OUs)
[N] Create NEW OUs from scratch (top level or inside existing OUs, with nested OUs)
[2] Undo a previous copy or create (uses the saved manifest)
[T] Self-test (creates temporary test OUs, copies them, verifies permissions, removes them)
[3] Exit and clean up
```

**First time? Run the self-test (`T`) in a lab, then rehearse your real task with `-WhatIf`.**

## Usage examples

Rehearse a copy without changing anything:

```powershell
.\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -NestedOUNames @{ 'Users' = 'Users-2027' } -WhatIf
```

Copy into a different parent OU, without delegated permissions:

```powershell
.\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -TargetParentDN "OU=Archive,DC=contoso,DC=com" -SkipPermissions -WhatIf
```

Use a specific domain controller, save logs somewhere else, and undo automatically if the copy fails:

```powershell
.\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -Server "dc01.contoso.com" -OutputPath "D:\ADLogs" -RollbackOnFailure
```

Run the self-test:

```powershell
.\Copy-OUStructure.ps1 -SelfTest
```

Undo a previous run (pick from a list that shows the OU names each run created):

```powershell
.\Copy-OUStructure.ps1 -Undo
```

Preview an undo of a specific run:

```powershell
.\Copy-OUStructure.ps1 -Undo -ManifestPath 'C:\temp\Copy-OUStructure\2026-12-16\Run_20261216_181500\Copy-OUStructure_20261216_181500_Manifest.json' -WhatIf
```

Unattended rehearsal (no questions asked):

```powershell
.\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -NoPrompt -WhatIf
```

Creating new OUs (option `N`) is available from the interactive menu only.

## Built-in help

The script has full PowerShell help, including every parameter and examples:

```powershell
Get-Help .\Copy-OUStructure.ps1 -Full
Get-Help .\Copy-OUStructure.ps1 -Examples
Get-Help .\Copy-OUStructure.ps1 -Parameter *
```

## Parameters

| Parameter | Purpose |
| --- | --- |
| `-SourceOU` | Name or full DN of the OU to copy |
| `-NewOUName` | Name for the new top-level OU |
| `-TargetParentDN` | DN of the container to create the new OU in (default: the source OU's parent) |
| `-NestedOUNames` | Hashtable of old nested OU name to new name |
| `-Server` | A specific domain controller to use |
| `-Credential` | Alternate credentials for the AD operations |
| `-SkipGPLinks` | Do not copy GPO links and Block Inheritance |
| `-SkipPermissions` | Do not copy delegated permissions |
| `-SelfTest` | Run the built-in self-test |
| `-TestParentDN` | Where the self-test creates its temporary OUs (default: domain root) |
| `-RollbackOnFailure` | Automatically undo what was created if a copy fails part-way |
| `-Undo` | Undo a previous run from its manifest |
| `-ManifestPath` | Manifest file to undo, used with `-Undo` |
| `-OutputPath` | Base folder for logs, results and manifests (default `C:\temp`) |
| `-NoPrompt` | Never ask questions (unattended use) |
| `-WhatIf` | Rehearse without changing anything |

`-CopyGPLinks` is kept for older command lines. GPO links are now copied by default.

## Logs and output

Every run gets its own folder:

```
<OutputPath>\Copy-OUStructure\<yyyy-MM-dd>\Run_<yyyyMMdd_HHmmss>\
```

Each folder contains:

- `*.log`: a sectioned, plain-English log with every command (`CMD`), its result (`RESULT`), operator inputs (`INPUT`), decisions and a run summary
- `*_Results.csv`: one row per OU with its final status
- `*_Manifest.json`: what was created, used by undo

These files can contain real OU names and server details. Do not publish them.

## Troubleshooting

1. Open the newest log and search for `[ERROR]`, `[FATAL]` and `[WARN]`.
2. The `CMD` line just above a failing `RESULT` line is the exact command that failed. Paste it into a console to reproduce.
3. `STEP n:` banners split the log into operations.
4. Run with `-WhatIf` to rehearse everything except the changes themselves.

## Disclaimer

This script changes Active Directory. It is provided as is, without warranty. Test it in a lab first, rehearse with `-WhatIf`, and make sure you have the authority to make the change. You are responsible for how you use it.

## Contributing

Issues and pull requests are welcome. When you report a problem, include the PowerShell version, the error from the log, and what you expected. Remove real OU names, server names and account names from anything you paste.

## License

MIT. See [LICENSE](LICENSE).

## Author

Frederick Thompson
