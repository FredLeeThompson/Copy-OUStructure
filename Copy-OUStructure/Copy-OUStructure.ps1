<#
.SYNOPSIS
    Copies an Active Directory OU structure (OU containers only) into a new, renamed OU tree,
    with a built-in UNDO for anything the script created.

.DESCRIPTION
    COPY
    Takes an existing OU (by name or full distinguished name), reads the whole OU tree under it
    (every nested OU, at any depth), and builds a matching tree under a new name. You choose the
    new name for the top-level OU and for every nested OU underneath it.

    WHAT IS COPIED
      - The OU containers themselves (the structure of the tree)
      - Description, ManagedBy, address fields (Street, City, State, PostalCode, Country) and the other
        informational OU attributes (PO box, see also, business category, phone, fax, office, display name)
      - "Protect from accidental deletion" setting
      - GPO links (gPLink) and Block Inheritance (gPOptions)   (skip with -SkipGPLinks)
      - Delegated permissions: the explicit permission entries (ACEs) on each OU, and its "block inheritance"
        permission setting   (skip with -SkipPermissions)

    WHAT IS NOT COPIED
      - Users, computers, groups, contacts, or ANY other objects inside the OUs
        (the script only ever creates OUs; it never reads, moves or copies leaf objects)
      - Permissions that the new OU simply inherits from its NEW parent (they come from wherever the copy is placed)
      - Auditing entries (SACL) and the OU owner (they stay at the defaults of the new OU)

    CREATE NEW OUs (menu option N)
    Builds brand-new OUs from scratch instead of copying. You choose where they go (the domain top level, one existing
    OU, or several existing OUs), how many new OUs to create there, and each name. For every new OU you can also create
    nested OUs (one level) and choose whether to protect each from accidental deletion. Names are checked for invalid
    characters, duplicates and existing OUs before anything is created. You review the plan and type YES. Creation goes
    parent first, every OU is recorded in an undo manifest, and a verify step checks what was created. This option is
    only available from the interactive menu (there is no command-line switch for it).

    UNDO
    Every OU the script creates is recorded (name + ObjectGUID) in a manifest file as soon as it is
    created. If a run fails part-way you are offered an immediate UNDO, or you can undo any earlier
    run later from the menu (or with -Undo). Undo is deliberately conservative:
      - It only removes OUs listed in the manifest, matched by ObjectGUID (not by name).
      - It removes deepest OUs first and ONLY removes an OU that is empty. If someone has put a
        user/computer/group (or anything else) inside, that OU is left alone and reported.
        It never uses -Recursive and never forces a delete.
      - It temporarily clears "Protect from accidental deletion" to delete, and puts it back if the
        delete fails.

    SAFETY BEHAVIOR
      - All checks run BEFORE any change is made (module, DC, source OU, target, names, collisions).
      - Nothing is created until you review the plan and type YES (skipped with -WhatIf).
      - If a fatal problem occurs, the script stops and tells you. It never retries a different way
        to "force" a change. Only transient connection errors are retried.

    LOGGING (for auditing)
      <OutputPath>\Copy-OUStructure\<yyyy-MM-dd>\Run_<yyyyMMdd_HHmmss>\ (folders the script creates itself; every run
      gets its own Run_ folder; the default <OutputPath> is C:\temp) holds, per run:
        - <name>_<timestamp>.log        Sectioned, plain-English log: every command run (CMD) and its
                                        result (RESULT), operator inputs (INPUT), decisions and a run summary
        - <name>_<timestamp>_Results.csv  One row per OU with its final status
        - <name>_<timestamp>_Manifest.json  One per copy run; used by Undo

.PARAMETER SourceOU
    Name (e.g. "Contractors") or full DN of the OU to copy. If the name matches more than one OU you
    will be asked to pick one.

.PARAMETER NewOUName
    Name for the new top-level OU.

.PARAMETER TargetParentDN
    DN of the container the new OU is created in. Default: the same parent the source OU lives in.

.PARAMETER NestedOUNames
    Optional hashtable mapping OLD nested OU name -> NEW nested OU name, e.g. @{ 'Old' = 'New' }.
    Nested OUs not listed are prompted for (or keep their name when -NoPrompt is used).

.PARAMETER Server
    Optional domain controller to use. Default: the script scans for all writable DCs, tests which answer, and picks the
    only one automatically or lets you choose from a list. One DC is used for the whole run.

.PARAMETER Credential
    Optional alternate credentials for the AD operations.

.PARAMETER CopyGPLinks
    Kept for older command lines. GPO links and Block Inheritance are now copied by default (see -SkipGPLinks).

.PARAMETER SkipGPLinks
    Do NOT copy GPO links and Block Inheritance from the source OUs.

.PARAMETER SkipPermissions
    Do NOT copy delegated permissions (explicit ACEs and the block-inheritance permission setting).

.PARAMETER SelfTest
    Run the built-in self-test instead of a copy: creates a TEMPORARY test OU tree with known settings and permissions, copies
    it with the real copy code, compares source and copy check by check (all logged + CSV), then removes the test OUs.

.PARAMETER TestParentDN
    Where the self-test creates its temporary OUs (full DN). Default: the domain root.

.PARAMETER RollbackOnFailure
    If a copy fails part-way, automatically undo what was created (no question asked).
    Without this switch you are asked (interactive) or the OUs are left in place (-NoPrompt).

.PARAMETER Undo
    Undo a previous copy using its manifest file (see -ManifestPath). Without -ManifestPath you pick from
    the most recent manifests.

.PARAMETER ManifestPath
    Path to a *_Manifest.json file, used with -Undo.

.PARAMETER OutputPath
    Base folder for logs, results CSVs and undo manifests (default C:\temp). The script creates its own
      Copy-OUStructure\<yyyy-MM-dd>\Run_<time> folders under it. If omitted in an interactive run, the script asks
      (Enter = C:\temp). Undo searches this location and also C:\temp.

.PARAMETER WhatIf
    Standard PowerShell switch. Rehearses the whole run (all checks, the plan, the log) and shows what WOULD be created or
    removed, but changes nothing in Active Directory. Works for copy, create-new and undo. Run this first.

.PARAMETER Confirm
    Standard PowerShell switch. Asks for confirmation before each change. The script already requires a typed YES
    before it changes anything, so this is rarely needed.

.PARAMETER NoPrompt
    Never ask questions (unattended use). Required values must be supplied as parameters, the YES / UNDO
    confirmations are skipped, and unnamed nested OUs keep their original names.

.EXAMPLE
    .\Copy-OUStructure.ps1
    Interactive main menu: copy an OU, undo a previous copy, or exit.

.EXAMPLE
    .\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -NestedOUNames @{ 'Users' = 'Users-2027' } -WhatIf
    Shows exactly what would be created without changing anything.

.EXAMPLE
    .\Copy-OUStructure.ps1 -Undo -ManifestPath 'C:\temp\Copy-OUStructure\2026-12-16\Copy-OUStructure_20261216_181500_Manifest.json' -WhatIf
    Shows what an undo of that run would remove, without removing anything.

.EXAMPLE
    .\Copy-OUStructure.ps1 -SelfTest
    Runs the built-in self-test: creates a temporary OU tree, copies it with the real copy code, compares source and copy
    check by check, then removes the temporary OUs. Run this once in a lab or on a new domain before first real use.

.EXAMPLE
    .\Copy-OUStructure.ps1 -Undo
    Lists the most recent run manifests (with the names of the OUs each one created) and lets you pick one to undo.
    Only empty OUs from that manifest are removed, deepest first.

.EXAMPLE
    .\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -TargetParentDN "OU=Archive,DC=contoso,DC=com" -SkipPermissions -WhatIf
    Rehearses a copy into a different parent OU without copying delegated permissions.

.EXAMPLE
    .\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -Server "dc01.contoso.com" -OutputPath "D:\ADLogs" -RollbackOnFailure
    Copies using a specific domain controller, saves logs under D:\ADLogs\Copy-OUStructure\<date>\Run_<time>, and
    automatically undoes what was created if the copy fails part-way.

.EXAMPLE
    .\Copy-OUStructure.ps1 -SourceOU "Contractors" -NewOUName "Contractors-2027" -NoPrompt -WhatIf
    Unattended rehearsal: no questions are asked and unnamed nested OUs keep their original names.

.EXAMPLE
    Get-Help .\Copy-OUStructure.ps1 -Full
    Shows this complete help. Use -Examples for just the examples or -Parameter * for every parameter.

.INPUTS
    None. The script does not accept pipeline input.

.OUTPUTS
    None to the pipeline. It writes a log file, a Results CSV and an undo Manifest JSON for every run (see LOGGING).

.LINK
    https://learn.microsoft.com/powershell/module/activedirectory/

.NOTES
    Author       : Frederick Thompson
    Created      : 2026-12-16
    Version      : 1.5.0
    Script name  : Copy-OUStructure.ps1
    Requires     : Windows PowerShell 5.1+ (or PowerShell 7 on Windows), ActiveDirectory module (RSAT),
                   domain-joined machine / line of sight to a writable DC, rights to create (and, for undo,
                   delete) OUs in the target.
    License      : MIT (see the LICENSE file in the repository)
    Test first   : Run -SelfTest and a -WhatIf rehearsal in a lab or on a non-critical OU before any production use.
    Log folder   : C:\temp\Copy-OUStructure\<yyyy-MM-dd>\Run_<yyyyMMdd_HHmmss>  (created automatically for every run)
    Change log   : 1.5.0 - New -OutputPath (and a startup question): save logs/results/manifests under a folder of your choice; the script still makes its own dated Run_ folders there.
                   1.4.2 - Undo manifest list now shows the names of the OUs each manifest created (indented by depth).
                   1.4.1 - Every run now writes to its own sub-folder: C:\temp\Copy-OUStructure\<yyyy-MM-dd>\Run_<yyyyMMdd_HHmmss>\
                   1.4.0 - Menu option N: create brand-new OUs (domain top level or inside one/several existing OUs) with nested OUs under each.
                   1.3.1 - Fixed self-test crash (@() over generic lists), RESULT counts of 0 were logged as 1.
                   1.3.0 - Self-test mode (-SelfTest or menu option T): temporary test OUs, real copy, check-by-check verification, clean-up.
                   1.2.0 - Also copies delegated permissions (explicit ACEs + block-inheritance), more OU attributes, and GPO
                           links by default (-SkipGPLinks / -SkipPermissions to opt out).
                   1.1.2 - OU prompt: type * to browse every OU in the domain in pages and pick one by number.
                   1.1.1 - Domain controller is now chosen from a scanned list (auto if only one usable, else you pick).
                   1.1.0 - Added manifest + Undo (automatic offer on failure, standalone from menu / -Undo),
                           sectioned audit-style log listing every command and result, main menu that
                           returns to the menu after each action.
                   1.0.0 - Initial version.
    Graph/Entra  : Not used. This script is on-premises AD only, so there is no Graph sign-in to close.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Which OU to copy, what to call the copy, and where to put it.
    [string]$SourceOU,
    [string]$NewOUName,
    [string]$TargetParentDN,
    [hashtable]$NestedOUNames,
    # Connection options (a specific DC and/or alternate credentials).
    [string]$Server,
    [System.Management.Automation.PSCredential]$Credential,
    # Behaviour switches (see the help block at the top for the full description of each parameter).
    [switch]$CopyGPLinks,
    [switch]$SkipGPLinks,
    [switch]$SkipPermissions,
    # Self-test: creates temporary test OUs, copies them, verifies attributes + permissions, then removes them.
    [switch]$SelfTest,
    [string]$TestParentDN,
    [switch]$RollbackOnFailure,
    # Undo options: run an undo instead of a copy, optionally for a specific manifest file.
    [switch]$Undo,
    [string]$ManifestPath,
    # Where logs, results and manifests are saved (the script still creates its own Copy-OUStructure\<date>\Run_<time> folders under it).
    # Default C:\temp. When omitted in an interactive run the script asks.
    [string]$OutputPath,
    # Unattended mode: never ask questions (all required values must then be supplied as parameters).
    [switch]$NoPrompt
)

# ==============================================================================================
# CODE MAP / DEBUGGING GUIDE  (read this first when something goes wrong)
# ==============================================================================================
# HOW THE SCRIPT FLOWS
#   Entry point (bottom of file) -> Initialize-Logging -> Test-Environment -> then one of:
#     -Undo .......................  Start-UndoFromManifest -> Invoke-OUUndo
#     -SourceOU or -NoPrompt ......  Invoke-OUCopy (a single run)
#     (nothing) ...................  Show-MainMenu loop -> Invoke-OUCopy, Invoke-OUCreateNew (N) or Start-UndoFromManifest
#   Invoke-OUCopy stages: 1 list top-level OUs | 2 find the source OU + read its tree | 3 check target + new name |
#                         4 build the plan + name nested OUs | 5 review + type YES | 6 create OUs | 7 verify
#   When a stage fails, Invoke-Fatal throws 'FATAL: <message>'. The catch block in Invoke-OUCopy logs it, lists any
#   OUs already created and offers Undo.

# FUNCTION INDEX (top to bottom)
#   Write-LogRaw / Write-Log / Write-Section / Write-Stage ..... console + log output
#   Invoke-Fatal ............................................... stop with a clear message
#   Format-Quoted / Get-ServerText ............................. build the text shown on CMD log lines
#   Initialize-Logging ......................................... create C:\temp\Copy-OUStructure\<date> + the log header
#   Get-ParentDN / Get-DnDepth / ConvertTo-LdapFilterValue / Test-OUNameProblem ... small helpers (no AD calls)
#   Invoke-WithRetry ........................................... retries transient network errors ONLY
#   Invoke-ADCommand ........................................... runs ONE AD command and logs CMD + RESULT
#                                                                (every AD call in the script goes through it)
#   Test-ADObjectExists ........................................ does this DN exist? returns true/false
#   Read-ValidOUName ........................................... prompt for a valid, non-duplicate OU name
#   Save-Manifest .............................................. write the undo manifest (JSON)
#   Get-AclSignature / Invoke-SelfTest ......................... self-test: temp OUs -> real copy -> verify -> clean up
#   Test-DcReachable ........................................... TCP test of a DC's AD Web Services port (9389)
#   Test-Environment ........................................... OS / PowerShell / AD module / DC checks
#   Find-SimilarOUs / Write-OUMatchList / Resolve-SourceOU ..... find and choose the source OU
#   Select-OUFromList .......................................... paged browser of ALL OUs (type * at the OU prompt)
#   Invoke-OUUndo / Start-UndoFromManifest ..................... remove OUs listed in a manifest (safely)
#   Write-RunSummary ........................................... audit footer for a copy run
#   Invoke-OUCopy .............................................. the main copy workflow
#   Read-Count / Read-NewOUName / Invoke-OUCreateNew ........... menu N: create brand-new OUs (+ nested), same safety/undo/log model
#   Show-MainMenu .............................................. interactive menu

# WHERE TO LOOK WHEN DEBUGGING
#   1. Open the newest log in C:\temp\Copy-OUStructure and search for [ERROR], [FATAL] and [WARN].
#   2. The CMD line just above a failing RESULT line is the exact command that failed - paste it into a console.
#   3. 'STEP n:' banners split the log into operations; 'PROGRESS: stage x of 7' shows how far a copy got.
#   4. The Results CSV shows the final status of every OU; *_Manifest.json shows what was really created (Undo uses it).
#   5. Run with -WhatIf to rehearse everything except the changes themselves.
#   6. For deeper tracing temporarily use  Set-PSDebug -Trace 1  (and  Set-PSDebug -Off  afterwards).

# CONVENTIONS USED IN THE CODE
#   - $ErrorActionPreference = 'Stop' and Set-StrictMode 2.0: errors are never silent and a mistyped variable fails loudly.
#   - Splatting: AD cmdlets are called as  Cmdlet ... @adp  where $adp = $script:AdParams (Server / Credential).
#     Splatting needs a plain variable name, which is why functions make a local $adp copy.
#   - Script blocks passed to Invoke-ADCommand read variables from the CALLING function (PowerShell dynamic scoping),
#     so names used inside those blocks (e.g. $dn, $guid, $adp) must exist in the caller.
#   - -WhatIf:$false is added to log/manifest/CSV writes so that a -WhatIf dry run still produces its log.
#   - 'Not found' from Get-AD* is turned into an empty result with -NotFoundIsOk; every other error is re-thrown.
#   - Exceptions whose message starts with 'FATAL:' are deliberate stops (clear message); anything else is unexpected.

# ----------------------------------------------------------------------------------------------
# GLOBAL SETTINGS
# ----------------------------------------------------------------------------------------------
# Stop on any error so nothing is silently skipped; every call below is wrapped in try/catch.
$ErrorActionPreference = 'Stop'
# Strict mode: reading an uninitialised variable or a property that does not exist is an error. That catches typos
# early, and is why every $script: variable below is initialised and optional properties are checked with
# .PSObject.Properties before use.
Set-StrictMode -Version 2.0

# Script-scope state. These variables are shared by every function below (read and written with the $script: prefix).
# They are all initialised here because strict mode forbids reading a variable that was never set.
$script:ScriptName   = 'Copy-OUStructure'
$script:ScriptVer    = '1.5.0'
# LogRoot = the script's own folder in C:\temp. LogDir starts as today's dated sub-folder (yyyy-MM-dd); Initialize-Logging then moves it into a per-run sub-folder (Run_<yyyyMMdd_HHmmss>). The script creates both,
# and every file it writes (logs, CSVs, manifests) goes into LogDir, so C:\temp itself never fills up with files.
# The base folder is C:\temp unless -OutputPath was given (the entry point can also change it after asking the operator).
$script:OutputBase   = 'C:\temp'
if ($PSBoundParameters.ContainsKey('OutputPath') -and -not [string]::IsNullOrWhiteSpace($OutputPath)) { $script:OutputBase = $OutputPath.Trim() }
$script:LogRoot      = Join-Path $script:OutputBase $script:ScriptName
$script:LogDir       = Join-Path $script:LogRoot (Get-Date -Format 'yyyy-MM-dd')
$script:LogFile      = $null      # set once the log folder is verified
$script:CsvFile      = $null
$script:ManifestFile = $null      # manifest for the current copy run / the manifest being undone
$script:ManifestInfo = $null      # header fields written into the manifest
$script:AdParams     = @{}        # splatted into every AD cmdlet (Server / Credential)
$script:Created      = $null      # list of manifest entries (OUs created in the current run)
$script:Plan         = $null      # plan of OUs for the current run
$script:LastRunOk    = $false
$script:OpCounter    = 0          # step number used in log section headers
$script:DomainDn     = $null      # domain root DN (set in Test-Environment, used to list top-level OUs)

# ----------------------------------------------------------------------------------------------
# LOGGING / OUTPUT HELPERS
# ----------------------------------------------------------------------------------------------
function Write-LogRaw {
    <# Writes plain text (no timestamp) to the log file and, unless -FileOnly, to the console. #>
    param([string]$Text = '', [string]$Color = '', [switch]$FileOnly)
    # Step 1: append the text to the log file (only once logging has been initialised).
    if ($script:LogFile) {
        # -WhatIf:$false so a dry run (-WhatIf) still writes its log
        try { Add-Content -Path $script:LogFile -Value $Text -WhatIf:$false -ErrorAction Stop }
        catch { Write-Host "[LOGGING FAILED] $($_.Exception.Message)" -ForegroundColor DarkYellow }
    }
    # Step 2: echo the same text to the console, unless the caller asked for file-only output (used for the log header
    # and footer).
    if (-not $FileOnly) {
        if ($Color) { Write-Host $Text -ForegroundColor $Color } else { Write-Host $Text }
    }
}

function Write-Log {
    <#
        Writes one timestamped line to the console (colored) and the log file.
        Levels:  CMD = a command about to run | RESULT = what that command returned | INPUT = something the
        operator typed | STEP = progress | PASS/OK = good | WARN/ERROR/FATAL = problems | WHATIF = dry run
    #>
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'STEP', 'PASS', 'OK', 'WARN', 'ERROR', 'FATAL', 'WHATIF', 'CMD', 'RESULT', 'INPUT')][string]$Level = 'INFO'
    )
    # Build one log line: [timestamp] [LEVEL] message. The {1,-6} format pads the level to 6 characters so the columns
    # line up.
    $line = '[{0}] [{1,-6}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    # Console color for each level (the log file itself has no colors).
    $colors = @{ INFO = 'Gray'; STEP = 'Cyan'; PASS = 'Green'; OK = 'Green'; WARN = 'Yellow'; ERROR = 'Red'; FATAL = 'White'
        WHATIF = 'Magenta'; CMD = 'DarkGray'; RESULT = 'DarkGray'; INPUT = 'DarkCyan' }
    # Print to the console. FATAL gets a red background so it cannot be missed.
    if ($Level -eq 'FATAL') { Write-Host $line -ForegroundColor White -BackgroundColor Red }
    else { Write-Host $line -ForegroundColor $colors[$Level] }
    # Append the same line to the log file. A logging failure is shown on screen but never stops the script.
    if ($script:LogFile) {
        try { Add-Content -Path $script:LogFile -Value $line -WhatIf:$false -ErrorAction Stop }
        catch { Write-Host "[LOGGING FAILED] $($_.Exception.Message)" -ForegroundColor DarkYellow }
    }
}

function Write-Section {
    <# Starts a numbered section in the log (and console) so each operation is easy to find when auditing. #>
    param([Parameter(Mandatory)][string]$Title)
    # Increment the session-wide step counter so sections are numbered 1, 2, 3 ... in the log.
    $script:OpCounter++
    # Draw a banner (bar, numbered title, bar). Search the log for 'STEP n:' to jump straight to a section.
    $bar = '=' * 100
    Write-LogRaw ''
    Write-LogRaw $bar 'Cyan'
    Write-LogRaw ("STEP {0}: {1}" -f $script:OpCounter, $Title) 'Cyan'
    Write-LogRaw $bar 'Cyan'
}

function Write-Stage {
    <#
        Shows overall progress through a copy run: a log/console line ("PROGRESS: stage 3 of 7 (43%) - ...")
        plus a progress bar (Id 2) at the top of the PowerShell window.
    #>
    param([Parameter(Mandatory)][int]$Number, [Parameter(Mandatory)][string]$Text, [int]$Total = 7)
    # Percent complete BEFORE this stage runs (stage 1 of 7 = 0%). The bar is cleared when the run ends.
    $pct = [int](($Number - 1) / $Total * 100)
    Write-Log ("PROGRESS: stage {0} of {1} ({2}%) - {3}" -f $Number, $Total, $pct, $Text) -Level STEP
    # Progress bar Id 2 is the overall bar. The per-OU create/undo loops use the default Id 0, so the two bars do not
    # overwrite each other.
    Write-Progress -Id 2 -Activity 'Copy OU structure - overall progress' -Status ("Stage {0} of {1}: {2}" -f $Number, $Total, $Text) -PercentComplete $pct
}

function Invoke-Fatal {
    <# Raises a fatal error. The caller's catch block logs it, reports what was already done, and stops. #>
    param([Parameter(Mandatory)][string]$Message)
    # The 'FATAL:' prefix is how catch blocks tell a deliberate stop (clear message for the operator) from an unexpected
    # error (logged with a stack trace).
    throw "FATAL: $Message"
}

function Format-Quoted {
    <# Wraps text in single quotes (doubling any embedded quote) so logged commands can be read/pasted exactly. #>
    param([AllowNull()][string]$Text)
    # A single quote inside single quotes is written as two quotes, so logged commands can be pasted back into a console
    # unchanged.
    return "'" + ([string]$Text).Replace("'", "''") + "'"
}

function Get-ServerText {
    <# Text appended to logged AD commands, e.g. " -Server dc01.corp.local". #>
    # Build the ' -Server dc01 -Credential <supplied>' suffix appended to every logged AD command (the credential itself
    # is never logged).
    $t = ''
    if ($script:AdParams -and $script:AdParams.ContainsKey('Server')) { $t += " -Server $($script:AdParams['Server'])" }
    if ($script:AdParams -and $script:AdParams.ContainsKey('Credential')) { $t += ' -Credential <supplied>' }
    return $t
}

function Initialize-Logging {
    <# Creates today's dated log folder (C:\temp\Copy-OUStructure\yyyy-MM-dd) and proves it is writable BEFORE anything else happens. #>
    try {
        # Make sure today's dated folder exists (New-Item -Force also creates the parent folders if needed). -WhatIf:$false keeps this working during a
        # -WhatIf dry run.
        if (-not (Test-Path -LiteralPath $script:LogDir)) {
            $null = New-Item -Path $script:LogDir -ItemType Directory -Force -WhatIf:$false -ErrorAction Stop
        }
        # One timestamp is used in the names of the log and results CSV so they can be matched up later.
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        # Every run gets its OWN sub-folder inside today's dated folder (Run_<time>), so one run's log, results CSV and manifest(s)
        # stay together. From here on $script:LogDir points at that run folder, so every file the script writes goes into it.
        $script:LogDir = Join-Path $script:LogDir ("Run_{0}" -f $stamp)
        $null = New-Item -Path $script:LogDir -ItemType Directory -Force -WhatIf:$false -ErrorAction Stop
        $logPath = Join-Path $script:LogDir ("{0}_{1}.log" -f $script:ScriptName, $stamp)
        $csvPath = Join-Path $script:LogDir ("{0}_{1}_Results.csv" -f $script:ScriptName, $stamp)
        # Create the (empty) log file now. This proves the folder is writable before the script touches AD.
        Set-Content -Path $logPath -Value '' -WhatIf:$false -ErrorAction Stop
        $script:LogFile = $logPath
        $script:CsvFile = $csvPath
    }
    catch {
        # Without a log we do not make changes to AD. Stop here.
        Write-Host "FATAL: cannot write to $($script:LogDir): $($_.Exception.Message)" -ForegroundColor White -BackgroundColor Red
        throw
    }

    # Header block at the top of the log: who / what / where / which parameters.
    $bar = '#' * 100
    Write-LogRaw $bar -FileOnly
    Write-LogRaw "# $($script:ScriptName) v$($script:ScriptVer)  -  AUDIT LOG" -FileOnly
    Write-LogRaw "# Started    : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -FileOnly
    Write-LogRaw "# Operator   : $([Security.Principal.WindowsIdentity]::GetCurrent().Name)" -FileOnly
    Write-LogRaw "# Computer   : $env:COMPUTERNAME" -FileOnly
    Write-LogRaw "# PowerShell : $($PSVersionTable.PSVersion)  |  OS: $([Environment]::OSVersion.VersionString)" -FileOnly
    Write-LogRaw "# Log file   : $($script:LogFile)" -FileOnly
    Write-LogRaw '# Parameters :' -FileOnly
    # BoundParams = the parameters the script was started with (captured in the entry point). They are logged so an
    # auditor can see exactly how it was run.
    if ($script:BoundParams.Count -eq 0) { Write-LogRaw '#   (none - interactive)' -FileOnly }
    foreach ($k in $script:BoundParams.Keys) {
        $v = $script:BoundParams[$k]
        # Never write a credential (or a raw object) into the log; show a readable form instead.
        if ($k -eq 'Credential') { $v = '<supplied>' }
        elseif ($v -is [hashtable]) { $v = (($v.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ') }
        Write-LogRaw ("#   -{0} = {1}" -f $k, $v) -FileOnly
    }
    Write-LogRaw '# Legend     : CMD = command about to run | RESULT = what it returned | INPUT = operator typed this' -FileOnly
    Write-LogRaw $bar -FileOnly
}

# ----------------------------------------------------------------------------------------------
# GENERAL HELPERS
# ----------------------------------------------------------------------------------------------
function Get-ParentDN {
    <# Returns the DN with its first RDN removed (the parent container). Handles escaped commas. #>
    param([Parameter(Mandatory)][string]$Dn)
    # Regex: remove everything up to and including the first UNESCAPED comma. (?:\\.|[^,\\])+ means 'normal characters
    # or backslash-escaped characters', so 'OU=A\,B,OU=C,DC=x' correctly becomes 'OU=C,DC=x'.
    return ($Dn -replace '^(?:\\.|[^,\\])+,', '')
}

function Get-DnDepth {
    <# Counts RDN components in a DN (ignores escaped commas). Used for indenting the tree display. #>
    param([Parameter(Mandatory)][string]$Dn)
    # Split on commas that are NOT preceded by a backslash; the number of pieces is how many levels deep the DN is.
    return @($Dn -split '(?<!\\),').Count
}

function ConvertTo-LdapFilterValue {
    <# Escapes a string for safe use inside an LDAP filter. #>
    param([Parameter(Mandatory)][string]$Value)
    # LDAP filter escaping (RFC 4515): the characters \ * ( ) and NUL must be written as \5c \2a \28 \29 \00. Without
    # this, a name containing * or ( could change what the search matches.
    $v = $Value.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29')
    return $v.Replace([string][char]0, '\00')
}

function Test-OUNameProblem {
    <# Returns $null if the name is acceptable, otherwise a short description of the problem. #>
    param([string]$Name)
    # Rules for a valid OU name. Each check returns a plain-English reason; returning $null (last line) means the name
    # is acceptable.
    if ([string]::IsNullOrWhiteSpace($Name)) { return 'name is empty' }
    # AD limits an OU's name (its RDN) to 64 characters.
    if ($Name.Length -gt 64) { return 'name is longer than 64 characters' }
    # Leading and trailing spaces are not allowed in an RDN.
    if ($Name -ne $Name.Trim()) { return 'name has leading or trailing spaces' }
    # A leading # makes AD treat the value as hex-encoded data.
    if ($Name.StartsWith('#')) { return 'name cannot start with #' }
    # These characters have special meaning inside a distinguished name (and * is a wildcard in searches). They CAN be
    # escaped, but this script rejects them to keep DNs and filters simple and safe.
    if ($Name -match '[,+"\\<>;=*]') { return 'name contains one of these characters: , + " \ < > ; = *' }
    # Control characters (tab, newline, ...) are never valid in a name.
    if ($Name -match '[\x00-\x1F]') { return 'name contains control characters' }
    return $null
}

function Invoke-WithRetry {
    <# Runs a script block; retries ONLY for transient connectivity errors. Everything else is re-thrown immediately. #>
    param(
        [Parameter(Mandatory)][scriptblock]$Action,
        [string]$Description = 'AD operation',
        [int]$MaxAttempts = 3,
        [int]$DelaySeconds = 5
    )
    # Try up to $MaxAttempts times. A success returns straight away; only transient network-type errors loop around
    # again.
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        # '& $Action' runs the caller's script block and its output flows straight back to our caller. 'return' leaves
        # the loop on success.
        try { & $Action; return }
        catch {
            # Decide whether the error is transient from its exception type NAME (compared as text so it works without
            # referencing the AD assembly types).
            $typeName = $_.Exception.GetType().Name
            $transient = $typeName -in @('ADServerDownException', 'TimeoutException', 'SocketException')
            # Transient and attempts remain: warn, wait, try again. Anything else falls through to 'throw', so real
            # errors (access denied, already exists, bad value) are never retried or hidden.
            if ($transient -and $attempt -lt $MaxAttempts) {
                Write-Log "Transient error ($typeName): $($_.Exception.Message). Retry $attempt of $($MaxAttempts - 1) in $DelaySeconds s." -Level WARN
                Start-Sleep -Seconds $DelaySeconds
                continue
            }
            throw
        }
    }
}

function Invoke-ADCommand {
    <#
        Runs ONE AD command and writes the audit trail:
            CMD     the exact command (as text)
            RESULT  SUCCESS + a short description, NOT FOUND (if -NotFoundIsOk), or FAILED + the error
        Returns the command's output (nothing if there is none). Errors are re-thrown for the caller to handle.
    #>
    param(
        [Parameter(Mandatory)][string]$Display,
        [Parameter(Mandatory)][scriptblock]$Action,
        [scriptblock]$Describe,
        [switch]$NotFoundIsOk
    )
    # 1) Audit trail: log the command text BEFORE it runs, so even a hang or crash shows what was being attempted.
    Write-Log $Display -Level CMD
    try {
        # 2) Run the command (with the transient-error retry).
        $cmdResult = Invoke-WithRetry -Description $Display -Action $Action
        # 3) Build the one-line RESULT text. The caller's -Describe script block can summarise the output (e.g. 'read 12
        # OU(s)').
        $cmdDetail = 'completed'
        if ($Describe) { $cmdDetail = [string](& $Describe $cmdResult) }
        Write-Log "SUCCESS - $cmdDetail" -Level RESULT
        # Return the output only if there is some. Returning nothing lets callers wrap the call in @() and get a clean
        # empty array.
        if ($null -ne $cmdResult) { return $cmdResult } else { return }
    }
    catch {
        # 4) Failure handling. 'Not found' can be a normal answer (existence checks), so it is logged as NOT FOUND and
        # returns nothing. Every other error is logged as FAILED and re-thrown to the caller.
        if ($NotFoundIsOk -and $_.Exception.GetType().Name -eq 'ADIdentityNotFoundException') {
            Write-Log 'NOT FOUND - no matching object (this can be expected)' -Level RESULT
            return
        }
        Write-Log ("FAILED - [{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message) -Level RESULT
        throw
    }
}

function Test-ADObjectExists {
    <# $true / $false for "does this DN exist". Any other error (DC down, access denied) is NOT swallowed. #>
    param([Parameter(Mandatory)][string]$Dn, [string]$Purpose = 'existence check')
    $adp = $script:AdParams
    # Look the object up by DN. -NotFoundIsOk turns 'no such object' into an empty result instead of an error, so the
    # answer is simply true/false. Any OTHER error (DC down, access denied) still stops the run.
    $found = Invoke-ADCommand -Display ("Get-ADObject -Identity {0}{1}    # {2}" -f (Format-Quoted $Dn), (Get-ServerText), $Purpose) `
        -Action { Get-ADObject -Identity $Dn @adp -ErrorAction Stop } `
        -Describe { param($x) 'object EXISTS' } -NotFoundIsOk
    # Empty result -> $false; an object -> $true.
    return [bool]$found
}

function Read-ValidOUName {
    <# Prompts until the user enters a valid, non-duplicate OU name. Enter alone accepts the default (if any). #>
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [string]$Default,
        [string[]]$Taken = @()
    )
    while ($true) {
        # Ask for a name; the loop repeats until the answer is usable.
        $raw = Read-Host $Prompt
        # Pressing Enter alone accepts the default (used for nested OUs: keep the old name). With no default a name is
        # required.
        if ([string]::IsNullOrWhiteSpace($raw)) {
            if ($Default) { $raw = $Default } else { Write-Log 'A name is required.' -Level WARN; continue }
        }
        $name = $raw.Trim()
        # Validate with the shared rules, then make sure the name is not already taken by a sibling OU in the new tree.
        $problem = Test-OUNameProblem -Name $name
        if ($problem) { Write-Log "'$name' is not valid: $problem." -Level WARN; continue }
        if ($Taken -contains $name) { Write-Log "'$name' is already used by another new OU at this level." -Level WARN; continue }
        Write-Log "Operator answered: $Prompt  =>  '$name'" -Level INPUT
        return $name
    }
}

# ----------------------------------------------------------------------------------------------
# MANIFEST (record of every OU created, used by Undo)
# ----------------------------------------------------------------------------------------------
function Save-Manifest {
    <#
        Rewrites the manifest JSON from the in-memory list. Called after EVERY creation so that even a crash
        leaves a usable record. If the manifest cannot be written this is FATAL (we refuse to keep creating OUs we
        could not undo).
    #>
    # Nothing to save yet (no copy run in progress, or a -WhatIf run, which creates nothing).
    if (-not $script:ManifestFile -or -not $script:ManifestInfo) { return }
    try {
        # The manifest = run details + the list of OUs created. [ordered] keeps the JSON keys in this order so the file
        # is easy to read by eye.
        # Build the list of OU entries as plain text/number fields (explicit copies), so the JSON writer never has to deal with
        # live AD objects or mixed types. A missing field becomes an empty value instead of an error under strict mode.
        $items = New-Object System.Collections.Generic.List[object]
        foreach ($e in $script:Created) {
            $names = @($e.PSObject.Properties.Name)
            $items.Add([ordered]@{
                    Index      = $(if ($names -contains 'Index') { $e.Index } else { 0 })
                    SourceDn   = $(if ($names -contains 'SourceDn') { [string]$e.SourceDn } else { '' })
                    NewDn      = $(if ($names -contains 'NewDn') { [string]$e.NewDn } else { '' })
                    ObjectGuid = $(if ($names -contains 'ObjectGuid') { [string]$e.ObjectGuid } else { '' })
                    CreatedAt  = $(if ($names -contains 'CreatedAt') { [string]$e.CreatedAt } else { '' })
                    Note       = $(if ($names -contains 'Note') { [string]$e.Note } else { '' })
                    UndoStatus = $(if ($names -contains 'UndoStatus') { [string]$e.UndoStatus } else { '' })
                    UndoAt     = $(if ($names -contains 'UndoAt') { [string]$e.UndoAt } else { '' })
                })
        }
        $doc = [ordered]@{
            ManifestVersion = 1
            Script          = $script:ScriptName
            ScriptVersion   = $script:ScriptVer
            RunStamp        = $script:ManifestInfo.RunStamp
            Operator        = $script:ManifestInfo.Operator
            Computer        = $script:ManifestInfo.Computer
            Server          = $script:ManifestInfo.Server
            SourceDn        = $script:ManifestInfo.SourceDn
            NewRootDn       = $script:ManifestInfo.NewRootDn
            CreatedOUs      = $items.ToArray()
        }
        # Rewrite the whole file each time (it is small). -Depth 6 makes sure the nested OU entries are written in full
        # instead of being cut off. If this write fails, the catch below calls Invoke-Fatal and the script stops:
        # carrying on would create OUs that Undo does not know about.
        ($doc | ConvertTo-Json -Depth 6) | Set-Content -Path $script:ManifestFile -Encoding UTF8 -WhatIf:$false -ErrorAction Stop
    }
    catch {
        # Include the failing statement so the log shows exactly where it went wrong.
        $where = ''
        if ($_.InvocationInfo -and $_.InvocationInfo.Line) { $where = "   [failed at: $($_.InvocationInfo.Line.Trim())]" }
        Invoke-Fatal "Could not write the undo manifest $($script:ManifestFile): $($_.Exception.Message)$where"
    }
}

# ----------------------------------------------------------------------------------------------
# DOMAIN CONTROLLER REACHABILITY CHECK (no changes made)
# ----------------------------------------------------------------------------------------------
function Test-DcReachable {
    <# Returns $true if a TCP connection to the DC's Active Directory Web Services port (9389) opens within the timeout.
       The AD cmdlets talk to a DC over ADWS, so this is the same door the script will actually use. Never throws. #>
    param(
        [Parameter(Mandatory)][string]$HostName,
        [int]$Port = 9389,
        [int]$TimeoutMs = 3000
    )
    Write-Log "TCP connect test: ${HostName}:$Port (timeout $TimeoutMs ms)" -Level CMD
    $ok = $false
    $err = ''
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        # BeginConnect + WaitOne gives us a short timeout (a plain Connect() can hang for about 20 seconds).
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) {
            $client.EndConnect($iar)   # throws if the connection was refused
            $ok = $true
        }
        else { $err = "no answer within $TimeoutMs ms" }
    }
    catch { $err = $_.Exception.Message }
    finally { $client.Close() }
    if ($ok) { Write-Log 'RESULT: reachable' -Level RESULT }
    else { Write-Log "RESULT: NOT reachable ($err)" -Level RESULT }
    return [bool]$ok
}

# ----------------------------------------------------------------------------------------------
# ENVIRONMENT CHECKS (no changes made)
# ----------------------------------------------------------------------------------------------
function Test-Environment {
    <# Verifies OS, PowerShell version, AD module and domain controller before anything else. #>
    Write-Section 'ENVIRONMENT CHECKS (no changes are made)'

    # 1. Operating system and PowerShell version. (The CMD lines in this function describe checks, not AD commands.)
    Write-Log "Check: operating system  ($env:OS)" -Level CMD
    if ($env:OS -ne 'Windows_NT') { Invoke-Fatal 'This script must run on Windows (it needs the ActiveDirectory module).' }
    Write-Log 'Windows detected.' -Level PASS
    Write-Log "Check: PowerShell version  ($($PSVersionTable.PSVersion))" -Level CMD
    if ($PSVersionTable.PSVersion -lt [version]'5.1') { Invoke-Fatal "PowerShell 5.1 or newer is required (found $($PSVersionTable.PSVersion))." }
    Write-Log "PowerShell $($PSVersionTable.PSVersion) is supported." -Level PASS

    # ActiveDirectory module: check, then import. We never install anything automatically.
    Write-Log 'Get-Module -Name ActiveDirectory' -Level CMD
    if (-not (Get-Module -Name ActiveDirectory)) {
        Write-Log 'RESULT: not loaded yet' -Level RESULT
        Write-Log 'Get-Module -ListAvailable -Name ActiveDirectory' -Level CMD
        if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
            Invoke-Fatal ('The ActiveDirectory PowerShell module is not installed. Install RSAT, e.g. (elevated): ' +
                'Add-WindowsCapability -Online -Name "Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0"')
        }
        Write-Log 'RESULT: module is installed' -Level RESULT
        Write-Log 'Import-Module ActiveDirectory' -Level CMD
        try { Import-Module ActiveDirectory -ErrorAction Stop }
        catch { Invoke-Fatal "ActiveDirectory module could not be loaded: $($_.Exception.Message)" }
        Write-Log 'SUCCESS - module imported' -Level RESULT
    }
    else { Write-Log 'RESULT: module already loaded' -Level RESULT }
    Write-Log 'ActiveDirectory module is ready.' -Level PASS

    # Credentials / server selection
    # Reset the shared AD parameters. From here on every AD cmdlet is called with @adp (splatting) so it always uses the
    # same DC and credential.
    $script:AdParams = @{}
    if ($Credential) { $script:AdParams['Credential'] = $Credential }

    # Pick ONE writable DC and use it for the entire run (consistent reads and writes).
    $adp = $script:AdParams   # local copy: splatting needs a plain variable name
    try {
        if ($Server) {
            $dcInfo = Invoke-ADCommand -Display "Get-ADDomainController -Identity $(Format-Quoted $Server)$(Get-ServerText)" `
                -Action { Get-ADDomainController -Identity $Server @adp -ErrorAction Stop } `
                -Describe { param($x) "found DC $($x.HostName)" }
            $dcName = [string]$dcInfo.HostName
        }
        else {
            # No -Server given: scan for EVERY domain controller, then pick one (automatically if only one is usable,
            # otherwise the operator chooses). Windows' own "closest DC" guess is only used as a hint / fallback.
            $dcInfo = $null
            $dcName = ''

            # Step A: list all DCs in the domain. A failed scan is not fatal here; we fall back to Windows discovery below.
            $allDcs = @()
            try {
                $allDcs = @(Invoke-ADCommand -Display "Get-ADDomainController -Filter *$(Get-ServerText)" `
                    -Action { Get-ADDomainController -Filter * @adp -ErrorAction Stop } `
                    -Describe { param($x) "found $(@($x | Where-Object { $null -ne $_ }).Count) domain controller(s)" })
            }
            catch { Write-Log "Could not scan for domain controllers ($($_.Exception.Message)). Falling back to automatic discovery." -Level WARN }

            if ($allDcs.Count -gt 0) {
                # Step B: ask Windows which DC it would pick by default (used only to mark it in the list). Failure is fine.
                $defaultDc = ''
                try {
                    $disc = Invoke-ADCommand -Display 'Get-ADDomainController -Discover -Service ADWS -Writable' `
                        -Action { Get-ADDomainController -Discover -Service ADWS -Writable -ErrorAction Stop } `
                        -Describe { param($x) "Windows default DC would be $(@($x.HostName)[0])" }
                    $defaultDc = [string]($disc.HostName | Select-Object -First 1)
                }
                catch { Write-Log "Could not determine the Windows default DC ($($_.Exception.Message)); continuing." -Level WARN }

                # Step C: drop read-only DCs (they cannot accept new OUs) and test each writable DC.
                $writableDcs = @($allDcs | Where-Object { -not $_.IsReadOnly })
                $rodcCount = $allDcs.Count - $writableDcs.Count
                if ($rodcCount -gt 0) { Write-Log "Skipping $rodcCount read-only domain controller(s) (RODCs cannot accept new OUs)." -Level INFO }
                if ($writableDcs.Count -eq 0) { Invoke-Fatal 'Domain controllers were found, but none of them are writable. Specify a writable DC with -Server.' }
                Write-Log "Found $($writableDcs.Count) writable domain controller(s). Testing which ones answer..." -Level STEP
                $cands = @()
                foreach ($d in ($writableDcs | Sort-Object { [string]$_.HostName })) {
                    $h = [string]$d.HostName
                    $up = @(Test-DcReachable -HostName $h) | Select-Object -Last 1
                    $cands += [pscustomobject]@{
                        Dc = $d; Host = $h; Site = [string]$d.Site; Ip = [string]$d.IPv4Address
                        Roles = (@($d.OperationMasterRoles) -join ','); Up = [bool]$up
                        IsDefault = ($defaultDc -and ($h -ieq $defaultDc))
                    }
                }
                $reachable = @($cands | Where-Object { $_.Up })
                if ($reachable.Count -eq 0) { Invoke-Fatal 'None of the domain controllers answered on the AD Web Services port (9389). Check VPN / network, or specify -Server.' }

                # Step D: choose. One reachable DC = automatic. Several = operator picks (or -NoPrompt takes the default).
                if ($reachable.Count -eq 1) {
                    $pick = $reachable[0]
                    Write-Log "Only one usable domain controller was found: $($pick.Host). Selecting it automatically." -Level PASS
                }
                else {
                    Write-Log "Available domain controllers ($($reachable.Count) reachable of $($cands.Count) writable):" -Level INFO
                    for ($i = 0; $i -lt $cands.Count; $i++) {
                        $c = $cands[$i]
                        $status = if ($c.Up) { 'reachable' } else { 'NOT reachable (cannot be selected)' }
                        $tag = if ($c.IsDefault) { '  <- Windows default' } else { '' }
                        $roleText = if ($c.Roles) { "  roles: $($c.Roles)" } else { '' }
                        Write-Log ("  [{0}] {1}  site: {2}  ip: {3}  {4}{5}{6}" -f ($i + 1), $c.Host, $c.Site, $c.Ip, $status, $roleText, $tag) -Level INFO
                    }
                    $pick = $null
                    if ($NoPrompt) {
                        # Unattended: prefer the Windows default if it is reachable, otherwise the first reachable DC.
                        $pick = $reachable | Where-Object { $_.IsDefault } | Select-Object -First 1
                        if (-not $pick) { $pick = $reachable[0] }
                        Write-Log "-NoPrompt: using domain controller $($pick.Host)." -Level WARN
                    }
                    while (-not $pick) {
                        $ans = Read-Host "Enter the number of the domain controller to use (1-$($cands.Count))"
                        Write-Log "Domain controller choice typed: '$ans'" -Level INPUT
                        $n = 0
                        if ([int]::TryParse(([string]$ans).Trim(), [ref]$n) -and $n -ge 1 -and $n -le $cands.Count) {
                            if ($cands[$n - 1].Up) { $pick = $cands[$n - 1] }
                            else { Write-Log "DC [$n] did not answer, so it cannot be used. Pick another." -Level WARN }
                        }
                        else { Write-Log "Please type a number from 1 to $($cands.Count)." -Level WARN }
                    }
                    Write-Log "Selected domain controller: $($pick.Host)" -Level PASS
                }
                $dcInfo = $pick.Dc
                $dcName = $pick.Host
            }
            else {
                # Fallback: the scan returned nothing, so let Windows pick (discovery uses the current logon; the Discover
                # parameter set does not take -Credential).
                Write-Log 'No domain controller list available; using Windows automatic discovery instead.' -Level WARN
                $dcInfo = Invoke-ADCommand -Display 'Get-ADDomainController -Discover -Service ADWS -Writable' `
                    -Action { Get-ADDomainController -Discover -Service ADWS -Writable -ErrorAction Stop } `
                    -Describe { param($x) "discovered DC $(@($x.HostName)[0])" }
                $dcName = [string]($dcInfo.HostName | Select-Object -First 1)
            }
        }
    }
    catch {
        # Deliberate FATAL stops raised above pass through unchanged; anything else gets the friendly wrapper.
        if ($_.Exception.Message -like 'FATAL:*') { throw }
        Invoke-Fatal "Could not find or reach a domain controller. Is this machine domain-joined / on VPN? Details: $($_.Exception.Message)"
    }
    if (-not $dcName) { Invoke-Fatal 'A domain controller was found but returned no host name.' }
    # A read-only DC (RODC) cannot accept new OUs, so refuse it up front instead of failing at the first create.
    if ($dcInfo.PSObject.Properties.Name -contains 'IsReadOnly' -and $dcInfo.IsReadOnly) {
        Invoke-Fatal "Domain controller $dcName is read-only (RODC). Specify a writable DC with -Server."
    }
    # Pin the chosen DC for the whole session. All reads and writes use this one DC so we never read stale data from a
    # different replica.
    $script:AdParams['Server'] = $dcName
    Write-Log "Using domain controller: $dcName (writable) for the whole session." -Level PASS

    # Prove we can read the domain through that DC.
    $adp = $script:AdParams
    try {
        $domain = Invoke-ADCommand -Display "Get-ADDomain$(Get-ServerText)" -Action { Get-ADDomain @adp -ErrorAction Stop } `
            -Describe { param($x) "domain $($x.DNSRoot)" }
    }
    catch { Invoke-Fatal "Connected to $dcName but could not read the domain: $($_.Exception.Message)" }
    # Remember the domain root DN (for example DC=corp,DC=local). It is used to list top-level OUs and to search the
    # whole domain.
    $script:DomainDn = [string]$domain.DistinguishedName
    Write-Log "Domain: $($domain.DNSRoot)  |  Running as: $([Security.Principal.WindowsIdentity]::GetCurrent().Name)" -Level PASS
}

function Find-SimilarOUs {
    <# Searches the whole domain for OUs whose name CONTAINS the text (case-insensitive). Logs the command and result. #>
    param([Parameter(Mandatory)][string]$Text, [string[]]$Properties = @())
    $adp = $script:AdParams
    $base = $script:DomainDn
    if ([string]::IsNullOrWhiteSpace($base)) { Invoke-Fatal 'The domain root DN is not known, so OUs cannot be searched.' }
    # Escape the typed text so it is matched literally in the LDAP filter (the * wildcards added below are intentional).
    $esc = ConvertTo-LdapFilterValue -Value $Text.Trim()
    $propText = ''
    if ($Properties.Count -gt 0) { $propText = " -Properties $($Properties -join ',')" }
    # (ou=*text*) means 'name contains text'. The search covers the whole domain (-SearchBase = domain root,
    # -SearchScope Subtree). -Properties is only requested when the caller needs the attributes later (e.g. to copy
    # them).
    $hits = @(Invoke-ADCommand -Display "Get-ADOrganizationalUnit -LDAPFilter '(ou=*$esc*)' -SearchBase $(Format-Quoted $base) -SearchScope Subtree$propText$(Get-ServerText)" `
            -Action {
            if ($Properties.Count -gt 0) { Get-ADOrganizationalUnit -LDAPFilter "(ou=*$esc*)" -SearchBase $base -SearchScope Subtree -Properties $Properties @adp -ErrorAction Stop }
            else { Get-ADOrganizationalUnit -LDAPFilter "(ou=*$esc*)" -SearchBase $base -SearchScope Subtree @adp -ErrorAction Stop }
        } `
            -Describe { param($x) "$(@($x | Where-Object { $null -ne $_ }).Count) OU(s) matched" })
    # Sorted by name so the numbered list is stable and easy to scan.
    return @($hits | Sort-Object Name)
}

function Write-OUMatchList {
    <# Prints a numbered list of matching OUs (console + log). Same-name matches are flagged. #>
    param([object[]]$Shown = @(), [int]$Total = 0, [Parameter(Mandatory)][string]$Text)
    Write-Log "OUs whose name contains '$Text': $Total found." -Level INFO
    $num = 0
    # One numbered line per OU: number, name, full DN, plus a flag when the name is exactly what was typed.
    foreach ($o in $Shown) {
        $num++
        $flag = ''
        if ($o.Name -ieq $Text) { $flag = '   <-- same name' }
        Write-LogRaw ("   {0,3}. {1,-35} {2}{3}" -f $num, $o.Name, $o.DistinguishedName, $flag) 'White'
    }
    # The caller only shows the first 25 matches; tell the operator how many were hidden.
    if ($Total -gt $Shown.Count) { Write-LogRaw ("        ... and {0} more. Type a more specific name to narrow the list." -f ($Total - $Shown.Count)) 'Yellow' }
    Write-LogRaw ''
}

function Select-OUFromList {
    <# Browse mode: scans EVERY OU in the domain, shows them in pages and lets the operator pick one by number.
       Keys: N / Space = next page, P = previous page, S = select a number, Q / Esc = cancel.
       Returns the chosen OU object (with the requested properties) or $null if cancelled. Read-only: no changes are made. #>
    param([string[]]$Properties = @('Description'), [int]$PageSize = 20)
    $adp = $script:AdParams
    $base = $script:DomainDn
    $props = $Properties   # script blocks below read this variable from this function's scope
    if ([string]::IsNullOrWhiteSpace($base)) { Invoke-Fatal 'The domain root DN is not known, so OUs cannot be listed.' }

    # Step 1: read every OU in the domain (one query, logged as CMD + RESULT like every other AD command).
    Write-Log 'Scanning the whole domain for all OUs...' -Level STEP
    $all = @(Invoke-ADCommand -Display "Get-ADOrganizationalUnit -Filter * -SearchBase $(Format-Quoted $base) -SearchScope Subtree -Properties $($props -join ',')$(Get-ServerText)" `
            -Action { Get-ADOrganizationalUnit -Filter * -SearchBase $base -SearchScope Subtree -Properties $props @adp -ErrorAction Stop } `
            -Describe { param($x) "$(@($x | Where-Object { $null -ne $_ }).Count) OU(s) found in the whole domain" })

    # Step 2: sort alphabetically by OU name (case-insensitive). OUs with the same name are ordered by their full DN so
    # the order is always stable.
    $sorted = @($all | Sort-Object -Property @{ Expression = { ([string]$_.Name).ToLower() } }, @{ Expression = { ([string]$_.DistinguishedName).ToLower() } })
    $total = $sorted.Count
    if ($total -eq 0) { Write-Log 'No OUs were found in the domain.' -Level WARN; return $null }
    $pages = [int][math]::Ceiling($total / $PageSize)
    $page = 0
    # $notice holds a warning to show at the TOP of the next screen, so the key help is always the last line.
    $notice = ''

    # Step 3: page loop. $page is zero-based; the screen shows it as page+1.
    while ($true) {
        $start = $page * $PageSize
        $end = [math]::Min($start + $PageSize, $total) - 1
        Write-LogRaw ''
        if ($notice) { Write-Log $notice -Level WARN; $notice = '' }
        Write-LogRaw ("=== ALL OUs - page {0} of {1}  (items {2}-{3} of {4}) ===" -f ($page + 1), $pages, ($start + 1), ($end + 1), $total) 'Cyan'
        for ($i = $start; $i -le $end; $i++) {
            Write-LogRaw ("   {0,4}. {1,-32} {2}" -f ($i + 1), $sorted[$i].Name, $sorted[$i].DistinguishedName) 'White'
        }
        Write-Host '  [N] or Space = next page   [P] = previous page   [number + Enter] = select that item   [Q] = cancel' -ForegroundColor Yellow

        # Read ONE key press (no Enter needed). Some hosts (for example the ISE) cannot do that, so fall back to typing.
        $k = ''
        $keyMode = $true   # $true = single key presses; $false = the host cannot do that, so a whole line was typed
        try { $k = ([string]$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown').Character).ToUpper() }
        catch { $keyMode = $false; $k = ([string](Read-Host 'Type N, P, Q (or an item number), then Enter')).Trim().ToUpper() }
        # A digit key starts a NUMBER entry (item numbers can have several digits, e.g. 12 or 107). In key mode keep reading
        # digits until Enter is pressed; Backspace deletes the last digit and Esc cancels the entry. (Before this, the first
        # digit alone was treated as the whole number, so typing 12 selected item 1.)
        if ($keyMode -and $k -match '^\d$') {
            $typedNum = $k
            Write-Host -NoNewline "  Item number: $typedNum"
            while ($true) {
                $nk = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
                if ($nk.VirtualKeyCode -eq 13) { break }                                  # Enter = done
                elseif ($nk.VirtualKeyCode -eq 27) { $typedNum = ''; break }              # Esc = cancel the entry
                elseif ($nk.VirtualKeyCode -eq 8) {                                       # Backspace
                    if ($typedNum.Length -gt 0) { $typedNum = $typedNum.Substring(0, $typedNum.Length - 1); Write-Host -NoNewline "`b `b" }
                }
                elseif ([string]$nk.Character -match '^\d$') { $typedNum += [string]$nk.Character; Write-Host -NoNewline ([string]$nk.Character) }
            }
            Write-Host ''
            $k = $typedNum
            if ([string]::IsNullOrWhiteSpace($k)) { $notice = 'Number entry cancelled.'; continue }
        }
        Write-Log "Operator key in OU browser: '$k'" -Level INPUT

        if ($k -eq 'N' -or $k -eq ' ') {
            if ($page -lt ($pages - 1)) { $page++ } else { $notice = 'Already on the last page.' }
        }
        elseif ($k -eq 'P') {
            if ($page -gt 0) { $page-- } else { $notice = 'Already on the first page.' }
        }
        elseif ($k -eq 'Q' -or $k -eq [string][char]27) {
            Write-Log 'OU browser cancelled.' -Level INFO
            return $null
        }
        elseif ($k -eq 'S' -or $k -match '^\d+$') {
            # A complete number (typed with Enter) or S, which still works: it asks for the number on its own line.
            $numText = $k
            if ($k -eq 'S') { $numText = [string](Read-Host "Enter the item number to copy (1-$total), or press Enter to go back to the list") }
            if ($k -eq 'S') { Write-Log "Operator answered: OU browser item number  =>  '$numText'" -Level INPUT }
            if ([string]::IsNullOrWhiteSpace($numText)) { continue }
            $n = 0
            if ([int]::TryParse($numText.Trim(), [ref]$n) -and $n -ge 1 -and $n -le $total) {
                Write-Log "Operator picked [$n]: $($sorted[$n - 1].DistinguishedName)" -Level INPUT
                return $sorted[$n - 1]
            }
            $notice = "Please enter a number from 1 to $total."
        }
        else { $notice = 'Unknown key. Use N, P, a number + Enter, or Q.' }
    }
}

function Resolve-SourceOU {
    <# Finds the source OU from a name or a DN. Interactive: shows a matching list to choose from. Fatal if not found, or ambiguous in unattended mode. #>
    param([Parameter(Mandatory)][string]$Identity, [bool]$Interactive, [bool]$FromPrompt = $false)
    $adp = $script:AdParams
    $props = @('Description', 'ManagedBy', 'StreetAddress', 'City', 'State', 'PostalCode', 'Country',
        'ProtectedFromAccidentalDeletion', 'gPLink', 'gPOptions')
    $propText = $props -join ','

    # Case 1: a full DN was given ('OU=...,DC=...'). Look it up directly; no search or list is needed.
    if ($Identity.Trim() -match '^OU=') {
        $ident = $Identity.Trim()
        $r = Invoke-ADCommand -Display "Get-ADOrganizationalUnit -Identity $(Format-Quoted $ident) -Properties $propText$(Get-ServerText)" `
            -Action { Get-ADOrganizationalUnit -Identity $ident -Properties $props @adp -ErrorAction Stop } `
            -Describe { param($x) "found $($x.DistinguishedName)" } -NotFoundIsOk
        if (-not $r) { Invoke-Fatal "Source OU not found: $ident" }
        return $r
    }

    # Case 2: a plain name. The loop below repeats every time the operator types a different name to search for.
    $text = $Identity.Trim()
    while ($true) {
        # Browse mode: a single * means 'show me every OU in pages so I can pick one'.
        if ($text -eq '*') {
            if (-not $Interactive) { Invoke-Fatal "Browsing ('*') needs an interactive session. Use the OU name or full DN instead." }
            $browsed = Select-OUFromList -Properties $props
            if ($browsed) { return $browsed }
            Invoke-Fatal 'No source OU was chosen.'
        }
        # Matching list: every OU whose name contains what was typed (exact-name matches are flagged).
        $found = @(Find-SimilarOUs -Text $text -Properties $props)
        $exact = @($found | Where-Object { $_.Name -ieq $text })

        if (-not $Interactive) {
            # Unattended: exact name only, never guess.
            if ($exact.Count -eq 0) { Invoke-Fatal "No OU named '$text' was found in the domain." }
            if ($exact.Count -eq 1) { return $exact[0] }
            Write-Log "More than one OU is named '$text':" -Level WARN
            foreach ($m in $exact) { Write-LogRaw "   $($m.DistinguishedName)" 'Yellow' }
            Invoke-Fatal "'$text' is ambiguous. Re-run with the full DN in -SourceOU."
        }

        # A name given on the command line that has exactly one exact match is used as before.
        if (-not $FromPrompt -and $exact.Count -eq 1) { return $exact[0] }

        # Show at most 25 matches so the screen stays readable. The numbers the operator can pick are the ones shown.
        $shown = @($found | Select-Object -First 25)
        if ($found.Count -eq 0) { Write-Log "No OU names contain '$text'." -Level WARN }
        else { Write-OUMatchList -Shown $shown -Total $found.Count -Text $text }

        if ($shown.Count -gt 0) { $question = "Enter the number of the OU to copy, type a different name to search again, type * to browse all OUs, or press Enter to cancel" }
        else { $question = "Type a different name to search again, type * to browse all OUs, or press Enter to cancel" }
        # The operator can (a) type a listed number, (b) type another name to search again, or (c) press Enter to
        # cancel.
        $pick = Read-Host $question
        Write-Log "Operator answered: matching-list prompt  =>  '$pick'" -Level INPUT
        if ([string]::IsNullOrWhiteSpace($pick)) { Invoke-Fatal 'No source OU was chosen.' }

        $n = 0
        # TryParse safely tests 'is this text a number?' without throwing an error. Only numbers inside the shown range
        # count as a pick.
        if ($shown.Count -gt 0 -and [int]::TryParse($pick.Trim(), [ref]$n) -and $n -ge 1 -and $n -le $shown.Count) {
            Write-Log "Operator picked [$n]: $($shown[$n - 1].DistinguishedName)" -Level INPUT
            return $shown[$n - 1]
        }

        # Anything else is a new name (or a full DN): run the same check again on it.
        $text = $pick.Trim()
        Write-Log "Searching again for the new name '$text'." -Level INFO
        if ($text -match '^OU=') { return (Resolve-SourceOU -Identity $text -Interactive $Interactive -FromPrompt $true) }
        # After the first search the operator is driving, so from now on always show the list (even when there is a
        # single exact match).
        $FromPrompt = $true
    }
}

# ----------------------------------------------------------------------------------------------
# UNDO: remove OUs listed in a manifest (safe, deepest first, empty OUs only)
# ----------------------------------------------------------------------------------------------
function Invoke-OUUndo {
    <#
        Removes OUs that this script created earlier (listed in a manifest). Used both for the automatic offer after a failed
        copy and for the standalone Undo. Phases: A locate each OU by GUID | B look inside each OU | C review (what will
        be removed / skipped) | confirm (type UNDO) | D remove deepest-first, stopping at the first failure |
        E record the results back into the manifest and summarise. It only removes EMPTY OUs and never forces anything.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items,   # manifest entries (NewDn, ObjectGuid ...)
        [Parameter(Mandatory)][string]$Reason,
        [bool]$Interactive = $true,
        [bool]$AlreadyConfirmed = $false
    )
    $adp = $script:AdParams
    $script:LastRunOk = $false
    # Drop any null entries so later code can assume every item is a real manifest entry.
    $Items = @($Items | Where-Object { $null -ne $_ })

    Write-Section 'UNDO - LOCATE THE OUs TO REMOVE (nothing is removed in this step)'
    Write-Log "Reason for undo: $Reason" -Level INFO
    if ($Items.Count -eq 0) { Write-Log 'Nothing to undo.' -Level OK; $script:LastRunOk = $true; return }
    Write-Log "$($Items.Count) OU(s) are listed for undo. Each is looked up by ObjectGUID (not by name)." -Level INFO

    # ---- A. Locate each OU by GUID ----
    # $work = one tracking record per OU: its manifest entry, GUID, current DN, children and State (Pending / Blocked /
    # AlreadyGone / Removed / Failed / NotAttempted).
    $work = New-Object System.Collections.Generic.List[object]
    # $guidSet = GUIDs of the OUs we found and intend to handle. Used to tell 'one of our own nested OUs' from 'someone
    # else's object' when looking inside an OU.
    $guidSet = @{}
    foreach ($it in $Items) {
        # The GUID never changes even if the OU is renamed or moved, which is why Undo finds OUs by GUID instead of by
        # name or DN.
        $guid = [string]$it.ObjectGuid
        $rec = [pscustomobject]@{ Entry = $it; Guid = $guid; LiveDn = ''; Children = @(); State = 'Pending'; Note = '' }
        # No GUID recorded (old or damaged manifest): we cannot prove which object it was, so we refuse to delete it.
        if ([string]::IsNullOrWhiteSpace($guid)) {
            $rec.State = 'Blocked'; $rec.Note = 'no ObjectGUID was recorded, so this OU cannot be identified safely'
            Write-Log "$($it.NewDn): $($rec.Note)" -Level WARN
        }
        else {
            # Look the OU up by GUID. Not found = it was already removed (or has not replicated to this DC yet).
            $live = Invoke-ADCommand -Display "Get-ADObject -Identity '$guid'$(Get-ServerText)    # find '$($it.NewDn)' by GUID" `
                -Action { Get-ADObject -Identity $guid @adp -ErrorAction Stop } `
                -Describe { param($x) "found at $($x.DistinguishedName) (class $($x.ObjectClass))" } -NotFoundIsOk
            if (-not $live) { $rec.State = 'AlreadyGone'; $rec.Note = 'no object with this GUID exists (already removed, or not replicated to this DC)' }
            elseif ([string]$live.ObjectClass -ne 'organizationalUnit') { $rec.State = 'Blocked'; $rec.Note = "GUID belongs to a '$($live.ObjectClass)', not an OU" }
            else { $rec.LiveDn = [string]$live.DistinguishedName; $guidSet[$guid] = $true }
        }
        $work.Add($rec)
    }

    # ---- B. Look inside each OU: anything that is not one of our own OUs blocks removal ----
    foreach ($rec in @($work | Where-Object { $_.State -eq 'Pending' })) {
        $dn = $rec.LiveDn
        # List everything directly inside this OU (any object type). The result decides below whether the OU is safe to
        # remove.
        $rec.Children = @(Invoke-ADCommand -Display "Get-ADObject -SearchBase $(Format-Quoted $dn) -SearchScope OneLevel -Filter *$(Get-ServerText)    # what is inside?" `
                -Action { Get-ADObject -SearchBase $dn -SearchScope OneLevel -Filter * @adp -ErrorAction Stop } `
                -Describe { param($x) "$(@($x | Where-Object { $null -ne $_ }).Count) direct child object(s)" })
    }

    # Deepest first, so a child is judged before its parent.
    $ordered = @($work | Where-Object { $_.State -eq 'Pending' } | Sort-Object { $_.LiveDn.Length } -Descending)
    # $blockedGuid = OUs we decided NOT to remove. A parent of a blocked OU must also be blocked because it can never be
    # empty.
    $blockedGuid = @{}
    foreach ($rec in $ordered) {
        $foreign = @()
        $blockedChild = $false
        # Classify each child: one of our own OUs (fine, it will be removed first) or a foreign object (user, computer,
        # other OU ...) which blocks removal.
        foreach ($kid in $rec.Children) {
            $kg = [string]$kid.ObjectGUID
            if ($guidSet.ContainsKey($kg)) { if ($blockedGuid.ContainsKey($kg)) { $blockedChild = $true } }
            else { $foreign += $kid }
        }
        # Any foreign object means this OU is NOT empty: leave it alone. The script never uses -Recursive and never
        # deletes other people's objects.
        if ($foreign.Count -gt 0) {
            $sample = (@($foreign | Select-Object -First 3 | ForEach-Object { "$($_.Name) [$($_.ObjectClass)]" }) -join ', ')
            $rec.State = 'Blocked'
            $rec.Note = "contains $($foreign.Count) object(s) this tool did not create (e.g. $sample) - left alone"
        }
        elseif ($blockedChild) { $rec.State = 'Blocked'; $rec.Note = 'contains a nested OU that cannot be removed - left alone' }
        if ($rec.State -eq 'Blocked') { $blockedGuid[$rec.Guid] = $true }
    }

    # ---- C. Show exactly what will happen ----
    Write-Section 'UNDO - REVIEW'
    foreach ($rec in $work) {
        $name = $rec.Entry.NewDn
        # Print the review list: what WILL be removed, what is already gone, and what will be skipped (with the reason).
        switch ($rec.State) {
            'Pending' { Write-LogRaw ("  WILL REMOVE   {0}" -f $name) 'Green' }
            'AlreadyGone' { Write-LogRaw ("  ALREADY GONE  {0}   ({1})" -f $name, $rec.Note) 'Gray' }
            default { Write-LogRaw ("  WILL SKIP     {0}   ({1})" -f $name, $rec.Note) 'Yellow' }
        }
    }
    # The final to-do list for the removal step, deepest OU first so children are always deleted before their parents.
    $removable = @($work | Where-Object { $_.State -eq 'Pending' } | Sort-Object { $_.LiveDn.Length } -Descending)
    Write-Log "Summary: $($removable.Count) to remove, $(@($work | Where-Object { $_.State -eq 'Blocked' }).Count) blocked, $(@($work | Where-Object { $_.State -eq 'AlreadyGone' }).Count) already gone." -Level INFO

    if ($removable.Count -gt 0) {
        # Dry run: show the plan only. Nothing is removed.
        if ($WhatIfPreference) {
            Write-Log 'WhatIf mode: nothing was removed.' -Level WHATIF
            $script:LastRunOk = $true
            return
        }
        if (-not $AlreadyConfirmed -and $Interactive) {
            # Typing the exact word UNDO (compared case-sensitively with -cne) is the final safety gate before anything
            # is deleted.
            $answer = Read-Host "Type UNDO (all caps) to remove these $($removable.Count) OU(s), anything else cancels"
            Write-Log "Operator typed: '$answer'" -Level INPUT
            if ($answer -cne 'UNDO') {
                Write-Log 'Undo cancelled by operator. Nothing was removed.' -Level WARN
                $script:LastRunOk = $true
                return
            }
        }
        elseif (-not $AlreadyConfirmed) { Write-Log '-NoPrompt: undo proceeds without a confirmation question.' -Level INFO }
    }

    # ---- D. Remove, deepest first. First failure stops the undo (no forcing). ----
    if ($removable.Count -gt 0) {
        Write-Section 'UNDO - REMOVING OUs (deepest first)'
        $n = $removable.Count
        $k = 0
        # $stop becomes $true on the first failure; the remaining OUs are then marked NotAttempted instead of being
        # forced.
        $stop = $false
        foreach ($rec in $removable) {
            $k++
            if ($stop) { $rec.State = 'NotAttempted'; $rec.Note = 'not attempted because an earlier removal failed'; continue }
            $dn = $rec.LiveDn
            $guid = $rec.Guid
            Write-Progress -Activity 'Undo: removing OUs' -Status "($k of $n) $dn" -PercentComplete ([int](($k - 1) / $n * 100))
            Write-Log "[$k/$n] Removing $dn" -Level STEP
            try {
                # Re-check the contents right before deleting (someone may have added something since the review).
                $kids = @(Invoke-ADCommand -Display "Get-ADObject -SearchBase $(Format-Quoted $dn) -SearchScope OneLevel -Filter *$(Get-ServerText)    # final emptiness check" `
                        -Action { Get-ADObject -SearchBase $dn -SearchScope OneLevel -Filter * @adp -ErrorAction Stop } `
                        -Describe { param($x) "$(@($x | Where-Object { $null -ne $_ }).Count) direct child object(s)" })
                if ($kids.Count -gt 0) {
                    $rec.State = 'Blocked'; $rec.Note = "is not empty ($($kids.Count) object(s)) - left alone"
                    Write-Log "$dn is not empty, skipping." -Level WARN
                    continue
                }

                $info = Invoke-ADCommand -Display "Get-ADOrganizationalUnit -Identity $(Format-Quoted $dn) -Properties ProtectedFromAccidentalDeletion$(Get-ServerText)" `
                    -Action { Get-ADOrganizationalUnit -Identity $dn -Properties ProtectedFromAccidentalDeletion @adp -ErrorAction Stop } `
                    -Describe { param($x) "ProtectedFromAccidentalDeletion = $($x.ProtectedFromAccidentalDeletion)" }
                # An OU with 'Protect from accidental deletion' ticked carries a deny-delete permission. We must clear
                # it to delete, and put it back if the delete fails.
                $wasProtected = [bool]$info.ProtectedFromAccidentalDeletion

                if ($wasProtected) {
                    $null = Invoke-ADCommand -Display "Set-ADObject -Identity $(Format-Quoted $dn) -ProtectedFromAccidentalDeletion `$false$(Get-ServerText)" `
                        -Action { Set-ADObject -Identity $dn -ProtectedFromAccidentalDeletion $false @adp -ErrorAction Stop }
                }
                try {
                    $null = Invoke-ADCommand -Display "Remove-ADOrganizationalUnit -Identity $(Format-Quoted $dn) -Confirm:`$false$(Get-ServerText)" `
                        -Action { Remove-ADOrganizationalUnit -Identity $dn -Confirm:$false @adp -ErrorAction Stop }
                }
                catch {
                    $origErr = $_
                    if ($wasProtected) {
                        try {
                            $null = Invoke-ADCommand -Display "Set-ADObject -Identity $(Format-Quoted $dn) -ProtectedFromAccidentalDeletion `$true$(Get-ServerText)    # restore protection after failed delete" `
                                -Action { Set-ADObject -Identity $dn -ProtectedFromAccidentalDeletion $true @adp -ErrorAction Stop }
                        }
                        catch { Write-Log "Could not restore deletion protection on ${dn}: $($_.Exception.Message)" -Level WARN }
                    }
                    # Re-throw the ORIGINAL delete error (saved in $origErr) so the real reason is what gets logged, not
                    # an error from the restore attempt.
                    throw $origErr
                }

                # Proof of removal: after Remove-ADOrganizationalUnit the GUID lookup must find nothing.
                $still = Invoke-ADCommand -Display "Get-ADObject -Identity '$guid'$(Get-ServerText)    # confirm it is gone" `
                    -Action { Get-ADObject -Identity $guid @adp -ErrorAction Stop } -NotFoundIsOk
                if ($still) { Invoke-Fatal "$dn still exists after the remove command." }
                $rec.State = 'Removed'
                Write-Log "Removed $dn" -Level OK
            }
            catch {
                # First failure stops the undo. What remains is reported and can be undone later by running Undo again.
                $rec.State = 'Failed'
                $rec.Note = $_.Exception.Message
                $stop = $true
                Write-Log "Could not remove ${dn}: $($_.Exception.Message)" -Level ERROR
                Write-Log 'Stopping the undo. The remaining OUs will NOT be touched. You can run Undo again later (it skips what is already removed).' -Level ERROR
            }
        }
        Write-Progress -Activity 'Undo: removing OUs' -Completed
    }

    # ---- E. Record results in the manifest and summarize ----
    Write-Section 'UNDO SUMMARY'
    foreach ($rec in $work) {
        # Write each OU's undo outcome back onto its manifest entry (-Force overwrites an older value) so the manifest
        # shows what happened.
        Add-Member -InputObject $rec.Entry -NotePropertyName UndoStatus -NotePropertyValue $rec.State -Force
        Add-Member -InputObject $rec.Entry -NotePropertyName UndoAt -NotePropertyValue (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') -Force
        $line = "{0,-13} {1}" -f $rec.State, $rec.Entry.NewDn
        if ($rec.Note) { $line += "   ($($rec.Note))" }
        $lvl = 'Gray'
        if ($rec.State -eq 'Removed') { $lvl = 'Green' } elseif ($rec.State -in 'Failed') { $lvl = 'Red' } elseif ($rec.State -in 'Blocked', 'NotAttempted') { $lvl = 'Yellow' }
        Write-LogRaw ("  $line") $lvl
    }
    try { Save-Manifest } catch { Write-Log "Could not update the manifest with undo results: $($_.Exception.Message)" -Level WARN }

    # Overall result: success only if nothing is left Failed, Blocked or NotAttempted.
    $bad = @($work | Where-Object { $_.State -in 'Failed', 'Blocked', 'NotAttempted' })
    if ($bad.Count -eq 0) { Write-Log 'Undo finished: everything listed was removed (or was already gone).' -Level OK; $script:LastRunOk = $true }
    else { Write-Log "Undo finished with $($bad.Count) OU(s) NOT removed (see above). Review them in ADUC." -Level WARN; $script:LastRunOk = $false }
}

function Start-UndoFromManifest {
    <# Standalone undo: pick (or be given) a manifest file from an earlier copy run and undo it. #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$Path, [bool]$Interactive)

    $script:LastRunOk = $false
    Write-Log '##### NEW OPERATION: UNDO A PREVIOUS COPY #####' -Level STEP
    Write-Section 'UNDO A PREVIOUS COPY - CHOOSE THE MANIFEST'
    try {
        if ([string]::IsNullOrWhiteSpace($Path)) {
            if (-not $Interactive) { Invoke-Fatal '-ManifestPath is required with -Undo when -NoPrompt is used.' }
            # Manifests live in dated sub-folders, so the search covers the whole log root (all dates).
            # Search the chosen output location and also the default C:\temp location (so older runs are still found).
            $searchRoots = @($script:LogRoot, (Join-Path 'C:\temp' $script:ScriptName) | Select-Object -Unique | Where-Object { Test-Path -LiteralPath $_ })
            Write-Log "Get-ChildItem -Path $(($searchRoots | ForEach-Object { Format-Quoted $_ }) -join ', ') -Filter '*_Manifest.json' -Recurse" -Level CMD
            # List the newest 10 manifests; the operator picks one by number.
            $files = @()
            if ($searchRoots.Count -gt 0) { $files = @(Get-ChildItem -Path $searchRoots -Filter '*_Manifest.json' -File -Recurse -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 10) }
            Write-Log "SUCCESS - $($files.Count) manifest file(s) found" -Level RESULT
            if ($files.Count -eq 0) { Invoke-Fatal "No manifest files were found in $($script:LogRoot). Nothing to undo." }
            Write-LogRaw ''
            for ($i = 0; $i -lt $files.Count; $i++) {
                $desc = ''
                # $ouLines = one display line per OU in this manifest (filled below; printed under the manifest name).
                $ouLines = @()
                try {
                    # Peek inside each manifest to show what it created and how many OUs are still left to undo.
                    $mm = Get-Content -Raw -Path $files[$i].FullName | ConvertFrom-Json
                    $total = @($mm.CreatedOUs).Count
                    $left = @($mm.CreatedOUs | Where-Object { $_.UndoStatus -notin 'Removed', 'AlreadyGone' }).Count
                    $desc = "{0}  ->  {1}  ({2} OU(s), {3} still to undo)" -f $mm.SourceDn, $mm.NewRootDn, $total, $left
                    # Names of the OUs this run created, so the operator can tell the runs apart. Indented by depth (relative to the
                    # shallowest OU in the manifest); [removed] marks OUs an earlier undo already took out. At most 15 are shown.
                    $ents = @($mm.CreatedOUs | Where-Object { $null -ne $_ })
                    if ($ents.Count -gt 0) {
                        $minDepth = ($ents | ForEach-Object { Get-DnDepth -Dn ([string]$_.NewDn) } | Measure-Object -Minimum).Minimum
                        foreach ($e in @($ents | Select-Object -First 15)) {
                            $edn = [string]$e.NewDn
                            $ename = $edn
                            # First RDN of the DN = the OU's own name (handles escaped commas).
                            if ($edn -match '^OU=((?:\\.|[^,\\])+),') { $ename = $Matches[1] }
                            $tag = ''
                            if ([string]$e.UndoStatus -in 'Removed', 'AlreadyGone') { $tag = '  [already removed]' }
                            $ouLines += ('{0}{1}{2}' -f ('    ' * ((Get-DnDepth -Dn $edn) - $minDepth)), $ename, $tag)
                        }
                        if ($ents.Count -gt 15) { $ouLines += "... and $($ents.Count - 15) more" }
                    }
                }
                catch { $desc = '(could not read this file)' }
                Write-LogRaw ("  [{0}] {1:yyyy-MM-dd HH:mm}  {2}" -f ($i + 1), $files[$i].LastWriteTime, $files[$i].Name)
                Write-LogRaw ("       {0}" -f $desc) 'Gray'
                foreach ($ol in $ouLines) { Write-LogRaw ("         - {0}" -f $ol) 'White' }
            }
            while ($true) {
                $pick = Read-Host "Enter the number of the run to undo (1-$($files.Count)), or press Enter to go back"
                if ([string]::IsNullOrWhiteSpace($pick)) { Write-Log 'No manifest chosen. Returning.' -Level INFO; $script:LastRunOk = $true; return }
                $n = 0
                if ([int]::TryParse($pick, [ref]$n) -and $n -ge 1 -and $n -le $files.Count) { $Path = $files[$n - 1].FullName; break }
                Write-Log 'Invalid selection.' -Level WARN
            }
            Write-Log "Operator chose manifest: $Path" -Level INPUT
        }

        Write-Log "Test-Path -LiteralPath $(Format-Quoted $Path)" -Level CMD
        if (-not (Test-Path -LiteralPath $Path)) { Invoke-Fatal "Manifest file not found: $Path" }
        Write-Log 'SUCCESS - file exists' -Level RESULT
        Write-Log "Get-Content -Raw -Path $(Format-Quoted $Path) | ConvertFrom-Json" -Level CMD
        # Read and parse the manifest. A damaged or foreign file stops here with a clear message and nothing is removed.
        try { $m = Get-Content -Raw -Path $Path -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
        catch { Invoke-Fatal "Manifest could not be read as JSON: $($_.Exception.Message)" }
        # Sanity check that this really is one of our manifests.
        if (-not ($m.PSObject.Properties.Name -contains 'CreatedOUs')) { Invoke-Fatal 'This file is not a Copy-OUStructure manifest (no CreatedOUs list).' }
        $entries = @($m.CreatedOUs)
        Write-Log "SUCCESS - manifest from run $($m.RunStamp): $($m.SourceDn) -> $($m.NewRootDn), $($entries.Count) OU(s) recorded" -Level RESULT

        # Prefer the DC that created the OUs (GUID lookups are reliable there before replication catches up).
        if (-not $Server -and $m.Server -and ([string]$m.Server -ne [string]$script:AdParams['Server'])) {
            $test = @{ Server = [string]$m.Server }
            if ($Credential) { $test['Credential'] = $Credential }
            try {
                $null = Invoke-ADCommand -Display "Get-ADDomain -Server $($m.Server)    # is the original DC reachable?" -Action { Get-ADDomain @test -ErrorAction Stop }
                $script:AdParams['Server'] = [string]$m.Server
                Write-Log "Switched to the DC that created these OUs: $($m.Server)" -Level PASS
            }
            catch { Write-Log "Original DC $($m.Server) is not reachable; staying on $($script:AdParams['Server']). Recently created OUs may not have replicated yet." -Level WARN }
        }

        # Load the manifest into the same script variables a normal copy run uses, so Invoke-OUUndo and Save-Manifest
        # behave identically in both cases.
        $script:ManifestFile = $Path
        $script:ManifestInfo = @{ RunStamp = $m.RunStamp; Operator = $m.Operator; Computer = $m.Computer; Server = $m.Server; SourceDn = $m.SourceDn; NewRootDn = $m.NewRootDn }
        $script:Created = New-Object System.Collections.Generic.List[object]
        # Older or partial entries may lack the UndoStatus / UndoAt fields; add them so later code can read them under
        # strict mode.
        foreach ($e in $entries) {
            if (-not ($e.PSObject.Properties.Name -contains 'UndoStatus')) { Add-Member -InputObject $e -NotePropertyName UndoStatus -NotePropertyValue '' }
            if (-not ($e.PSObject.Properties.Name -contains 'UndoAt')) { Add-Member -InputObject $e -NotePropertyName UndoAt -NotePropertyValue '' }
            $script:Created.Add($e)
        }
        # Only OUs not already removed by an earlier undo are processed (this makes Undo safe to run twice).
        $pending = @($entries | Where-Object { $_.UndoStatus -notin 'Removed', 'AlreadyGone' })
        if ($pending.Count -eq 0) { Write-Log 'Every OU in this manifest was already undone. Nothing to do.' -Level OK; $script:LastRunOk = $true; return }

        Invoke-OUUndo -Items $pending -Reason "Operator requested undo of manifest $Path" -Interactive $Interactive -WhatIf:$WhatIfPreference
    }
    catch {
        $msg = $_.Exception.Message
        if ($msg -like 'FATAL:*') { Write-Log $msg -Level FATAL } else { Write-Log "Unexpected error: $msg" -Level FATAL; Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR }
        Write-Log 'No OUs were removed by this step.' -Level INFO
        $script:LastRunOk = $false
    }
}

# ----------------------------------------------------------------------------------------------
# RUN SUMMARY (audit footer for a copy run)
# ----------------------------------------------------------------------------------------------
function Write-RunSummary {
    <#
        Writes the 'RUN SUMMARY' section at the end of a copy run: the overall outcome, a count per status, one block per OU
        (status, source DN, new DN, GUID, notes) and the path of the undo manifest. Called from the finally block of Invoke-OUCopy.
    #>
    param([Parameter(Mandatory)][string]$Outcome)
    Write-Section 'RUN SUMMARY'
    Write-Log "Overall outcome : $Outcome" -Level INFO
    if ($script:Plan -and $script:Plan.Count -gt 0) {
        # Count of OUs per final status (Created, Failed, Skipped ...).
        foreach ($g in @($script:Plan | Group-Object Status)) { Write-Log ("{0,-22}: {1} OU(s)" -f $g.Name, $g.Count) -Level INFO }
        Write-LogRaw ''
        Write-LogRaw ('  {0,-4} {1,-24} {2}' -f '#', 'STATUS', 'SOURCE OU  /  NEW OU')
        # Detail table: one block per OU with status, source DN, new DN, GUID and any note.
        foreach ($p in $script:Plan) {
            Write-LogRaw ('  {0,-4} {1,-24} {2}' -f $p.Index, $p.Status, $p.SourceDn)
            Write-LogRaw ('  {0,-4} {1,-24} -> {2}' -f '', '', $p.NewDn)
            if ($p.Guid) { Write-LogRaw ('  {0,-4} {1,-24}    ObjectGUID {2}' -f '', '', $p.Guid) }
            if ($p.Detail) { Write-LogRaw ("       Note: $($p.Detail)") 'Yellow' }
        }
    }
    # Point the reader at the manifest and at the exact command that would undo this run.
    if ($script:ManifestFile -and (Test-Path -LiteralPath $script:ManifestFile)) {
        Write-LogRaw ''
        Write-Log "Undo manifest   : $($script:ManifestFile)" -Level INFO
        Write-Log "To undo this run: .\$($script:ScriptName).ps1 -Undo -ManifestPath $(Format-Quoted $script:ManifestFile)   (or choose Undo in the menu)" -Level INFO
    }
}

# ----------------------------------------------------------------------------------------------
# MAIN WORKER: one full copy run (preflight -> plan -> confirm -> create -> verify)
# ----------------------------------------------------------------------------------------------
function Invoke-OUCopy {
    <#
        One complete copy run. Everything up to and including the YES confirmation is read-only.
        Stages: 1 discover top-level OUs | 2 source OU | 3 target + new name | 4 plan + nested names | 5 review + confirm |
                6 create | 7 verify.   Layout: try { ... } catch { report + offer Undo } finally { run summary + results CSV }.
        Per-OU status values: Pending, Created, CreatedWithWarnings, Failed, Skipped, WhatIf, Cancelled, RolledBack (...).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string]$SourceName,
        [string]$NewRootName,
        [string]$ParentDN,
        [hashtable]$NestedMap,
        [bool]$Interactive,
        [bool]$WithGPLinks,
        [bool]$WithPermissions = $true,
        [bool]$WithRollback
    )

    # Reset all per-run state so a second copy in the same session never inherits data from the first.
    $script:Created      = New-Object System.Collections.Generic.List[object]
    $script:Plan         = New-Object System.Collections.Generic.List[object]
    $script:LastRunOk    = $false
    $script:ManifestFile = $null
    $script:ManifestInfo = $null
    $adp = $script:AdParams
    # $outcome is the headline result printed in the run summary. It starts pessimistic and is set to a success value
    # only at the very end.
    $outcome = 'FAILED'

    try {
        Write-LogRaw ''
        # Structure of this function: try { stages 1-7 } catch { report + offer Undo } finally { summary + CSV }. Any
        # Invoke-Fatal inside the try jumps straight to the catch.
        Write-Log '##### NEW OPERATION: COPY OU STRUCTURE #####' -Level STEP

        # ==================================================================================
        # DISCOVER: list every top-level OU in the domain so the operator can see what exists
        # ==================================================================================
        Write-Stage -Number 1 -Text 'Discovering the top-level OUs in the domain'
        Write-Section 'DISCOVER TOP-LEVEL OUs IN THE DOMAIN (no changes are made)'
        try {
            # Local copy of the domain root DN: the script blocks passed to Invoke-ADCommand read it from this
            # function's scope.
            $domainDn = $script:DomainDn
            if ([string]::IsNullOrWhiteSpace($domainDn)) { Invoke-Fatal 'The domain root DN is not known.' }
            $topOUs = @(Invoke-ADCommand -Display "Get-ADOrganizationalUnit -SearchBase $(Format-Quoted $domainDn) -SearchScope OneLevel -Filter *$(Get-ServerText)" `
                    -Action { Get-ADOrganizationalUnit -SearchBase $domainDn -SearchScope OneLevel -Filter * @adp -ErrorAction Stop } `
                    -Describe { param($x) "found $(@($x | Where-Object { $null -ne $_ }).Count) top-level OU(s)" })
            $topOUs = @($topOUs | Sort-Object Name)
            if ($topOUs.Count -eq 0) {
                Write-Log 'No top-level OUs were found directly under the domain root. You can still type the name or full DN of a nested OU.' -Level WARN
            }
            else {
                Write-Log "Found $($topOUs.Count) top-level OU(s) directly under $domainDn :" -Level PASS
                $num = 0
                foreach ($t in $topOUs) {
                    $num++
                    Write-LogRaw ("   {0,3}. {1,-35} {2}" -f $num, $t.Name, $t.DistinguishedName) 'White'
                }
                Write-LogRaw ''
            }
        }
        catch {
            # Listing is only a convenience; a failure here must not block the copy (real problems are caught by the checks below).
            Write-Log "Could not list the top-level OUs: $($_.Exception.Message). Continuing." -Level WARN
        }

        # ==================================================================================
        # PRE-CHECKS: nothing in these steps changes AD
        # ==================================================================================
        Write-Stage -Number 2 -Text 'Checking the source OU and reading its nested OUs'
        Write-Section 'PRE-CHECK: SOURCE OU (no changes are made)'
        # $fromPrompt is $true when the operator TYPED the name here (so the matching list is shown) and $false when it
        # came from -SourceOU on the command line.
        $fromPrompt = $false
        if ([string]::IsNullOrWhiteSpace($SourceName)) {
            if (-not $Interactive) { Invoke-Fatal '-SourceOU is required when -NoPrompt is used.' }
            $SourceName = Read-Host 'Name (or full DN) of the OU you want to copy  (or type * to browse a list of ALL OUs)'
            Write-Log "Operator answered: source OU  =>  '$SourceName'" -Level INPUT
            if ([string]::IsNullOrWhiteSpace($SourceName)) { Invoke-Fatal 'No source OU was entered.' }
            $fromPrompt = $true
        }
        $src = Resolve-SourceOU -Identity $SourceName -Interactive $Interactive -FromPrompt $fromPrompt
        # From here on the source OU is identified by its full DN.
        $srcDn = [string]$src.DistinguishedName
        Write-Log "Source OU found: $srcDn" -Level PASS

        Write-Log 'Reading every OU under the source (nested OUs at any depth)...' -Level INFO
        # Attributes to read now so they can be copied later without another query per OU.
        # postOfficeBox ... displayName are the extra informational OU attributes; nTSecurityDescriptor holds the permissions
        # (ACL) that are copied after the OU is created.
        $treeProps = @('Description', 'ManagedBy', 'StreetAddress', 'City', 'State', 'PostalCode', 'Country',
            'ProtectedFromAccidentalDeletion', 'gPLink', 'gPOptions',
            'postOfficeBox', 'seeAlso', 'businessCategory', 'telephoneNumber', 'facsimileTelephoneNumber',
            'physicalDeliveryOfficeName', 'displayName', 'nTSecurityDescriptor')
        $tree = @(Invoke-ADCommand -Display "Get-ADOrganizationalUnit -SearchBase $(Format-Quoted $srcDn) -SearchScope Subtree -Filter * -Properties $($treeProps -join ',')$(Get-ServerText)" `
                -Action { Get-ADOrganizationalUnit -SearchBase $srcDn -SearchScope Subtree -Filter * -Properties $treeProps @adp -ErrorAction Stop } `
                -Describe { param($x) "read $(@($x | Where-Object { $null -ne $_ }).Count) OU(s)" })
        # A child DN is always longer than its parent DN, so sorting by length guarantees parents come first.
        $tree = @($tree | Sort-Object { $_.DistinguishedName.Length })
        # Safety net: after sorting by DN length the first entry must be the source OU itself. If not, the read was
        # incomplete and we stop.
        if ($tree.Count -eq 0 -or $tree[0].DistinguishedName -ne $srcDn) { Invoke-Fatal 'Could not read the source OU tree correctly (root OU missing from results).' }
        Write-Log "Found $($tree.Count) OU(s) in the source tree (the top-level OU plus $($tree.Count - 1) nested OU(s))." -Level PASS
        if ($tree.Count -eq 1) { Write-Log 'The source OU has no nested OUs; only the top-level OU will be created.' -Level WARN }

        Write-Stage -Number 3 -Text 'Checking the target location and the new OU name'
        Write-Section 'PRE-CHECK: TARGET LOCATION AND NEW NAME (no changes are made)'
        # Default target = the same parent as the source OU, so the copy appears next to the original.
        if ([string]::IsNullOrWhiteSpace($ParentDN)) { $ParentDN = Get-ParentDN -Dn $srcDn; Write-Log "No target given; using the source's parent: $ParentDN" -Level INFO }
        if (-not (Test-ADObjectExists -Dn $ParentDN -Purpose 'target parent must exist')) { Invoke-Fatal "Target parent does not exist: $ParentDN" }
        # Guard: copying a tree into itself would create a confusing structure, so the target must be outside the source
        # tree.
        if ($ParentDN -eq $srcDn -or $ParentDN.EndsWith(",$srcDn", [System.StringComparison]::OrdinalIgnoreCase)) {
            Invoke-Fatal 'The target parent is inside the source OU. Choose a target outside the tree you are copying.'
        }
        Write-Log "Target parent exists and is outside the source tree: $ParentDN" -Level PASS

        # New top-level name: loop until the name is valid, unused at the target and (interactive) confirmed after the
        # similar-name check. 'continue' = run the checks again with a new name; 'break' = name accepted.
        $rootName = $NewRootName
        while ($true) {
            if ([string]::IsNullOrWhiteSpace($rootName)) {
                if (-not $Interactive) { Invoke-Fatal '-NewOUName is required when -NoPrompt is used.' }
                $rootName = Read-ValidOUName -Prompt "New name for the TOP-LEVEL OU (copy of '$($src.Name)')"
            }
            $problem = Test-OUNameProblem -Name $rootName
            if ($problem) {
                if (-not $Interactive) { Invoke-Fatal "New OU name '$rootName' is not valid: $problem." }
                Write-Log "'$rootName' is not valid: $problem." -Level WARN; $rootName = $null; continue
            }
            $rootName = $rootName.Trim()
            # Where the new top-level OU will live. The next check makes sure nothing already exists there.
            $newRootDn = "OU=$rootName,$ParentDN"
            if (Test-ADObjectExists -Dn $newRootDn -Purpose 'new top-level OU must NOT already exist') {
                if (-not $Interactive) { Invoke-Fatal "An object already exists at $newRootDn. Pick a different name." }
                Write-Log "An object already exists at $newRootDn. Pick a different name." -Level WARN; $rootName = $null; continue
            }

            # Similar-name check: list existing OUs whose name contains what was typed, then let the operator
            # create the new OU anyway, or type a different name (which goes through every check above again).
            if ($Interactive) {
                $similar = @()
                try { $similar = @(Find-SimilarOUs -Text $rootName) }
                catch { Write-Log "Could not search for similar OU names: $($_.Exception.Message). Continuing." -Level WARN }
                # Always log the outcome of this check (even 0), so the audit log shows it ran and what it found.
                Write-Log "Similar-name check: $(@($similar).Count) existing OU(s) have a name containing '$rootName'." -Level INFO
                if (@($similar).Count -gt 0) {
                    $shownSimilar = @($similar | Select-Object -First 25)
                    Write-Log "Existing OUs already have names similar to '$rootName':" -Level WARN
                    Write-OUMatchList -Shown $shownSimilar -Total $similar.Count -Text $rootName
                    while ($true) {
                        $ans = Read-Host "Type C to create '$rootName' anyway, or type a different name to check again"
                        Write-Log "Operator answered: similar-name prompt  =>  '$ans'" -Level INPUT
                        if (-not [string]::IsNullOrWhiteSpace($ans)) { break }
                        Write-Log 'Please type C, or a different name.' -Level WARN
                    }
                    if ($ans.Trim() -ieq 'C') { Write-Log "Operator chose to create '$rootName' anyway." -Level INFO }
                    else {
                        $rootName = $ans.Trim()
                        Write-Log "Operator chose a different name: '$rootName'. Running the same checks on it." -Level INFO
                        continue
                    }
                }
            }
            break
        }
        Write-Log "New top-level OU name is valid and available: $newRootDn" -Level PASS

        # ==================================================================================
        # BUILD THE PLAN (name every nested OU)
        # ==================================================================================
        Write-Stage -Number 4 -Text 'Building the plan and naming the nested OUs'
        Write-Section 'BUILD THE PLAN AND CHOOSE NEW NAMES (no changes are made)'
        $map = @{}            # source DN -> plan item (case-insensitive)
        $takenByParent = @{}  # new parent DN -> names already assigned under it
        # Walk the source tree parents-first (the list is sorted that way). For each source OU decide its new name and
        # new parent and record that in a plan item.
        $index = 0
        foreach ($ou in $tree) {
            $index++
            $ouDn = [string]$ou.DistinguishedName
            $srcParent = Get-ParentDN -Dn $ouDn
            # The first OU is the source root: it gets the new top-level name and goes under the target parent.
            if ($index -eq 1) {
                $newName = $rootName
                $newParent = $ParentDN
            }
            else {
                if (-not $map.ContainsKey($srcParent)) { Invoke-Fatal "Internal ordering error: parent of $ouDn was not planned first." }
                # Every nested OU goes under the NEW copy of its source parent (looked up in $map).
                $newParent = $map[$srcParent].NewDn
                if (-not $takenByParent.ContainsKey($newParent)) { $takenByParent[$newParent] = New-Object System.Collections.Generic.List[string] }
                $taken = @($takenByParent[$newParent])
                $oldName = [string]$ou.Name
                $parentNewName = $map[$srcParent].NewName

                # Nested OU naming priority: (1) the -NestedOUNames hashtable, (2) ask the operator (Enter keeps the old
                # name), (3) with -NoPrompt keep the old name.
                if ($NestedMap -and $NestedMap.ContainsKey($oldName)) {
                    $newName = ([string]$NestedMap[$oldName]).Trim()
                    $problem = Test-OUNameProblem -Name $newName
                    if ($problem) { Invoke-Fatal "Name '$newName' supplied for nested OU '$oldName' is not valid: $problem." }
                    if ($taken -contains $newName) { Invoke-Fatal "Name '$newName' for nested OU '$oldName' duplicates another new OU under '$parentNewName'." }
                    Write-Log "Nested OU '$oldName' will be named '$newName' (from -NestedOUNames)." -Level INFO
                }
                elseif ($Interactive) {
                    $newName = Read-ValidOUName -Prompt "New name for nested OU '$oldName' (inside '$parentNewName') [Enter = keep '$oldName']" -Default $oldName -Taken $taken
                }
                else { $newName = $oldName; Write-Log "Nested OU '$oldName' keeps its name (-NoPrompt)." -Level INFO }
            }
            if (-not $takenByParent.ContainsKey($newParent)) { $takenByParent[$newParent] = New-Object System.Collections.Generic.List[string] }
            $takenByParent[$newParent].Add($newName)

            # One plan item per OU. Status / Detail / Guid start empty and are filled in as the run progresses; the same
            # objects feed the run summary and the results CSV.
            $item = [pscustomobject]@{
                Index          = $index
                Depth          = (Get-DnDepth -Dn $ouDn) - (Get-DnDepth -Dn $srcDn)
                SourceName     = [string]$ou.Name
                SourceDn       = $ouDn
                SourceParentDn = $srcParent
                NewName        = $newName
                NewParentDn    = $newParent
                NewDn          = "OU=$newName,$newParent"
                SourceObject   = $ou
                Status         = 'Pending'
                Detail         = ''
                Guid           = ''
            }
            $map[$ouDn] = $item
            $script:Plan.Add($item)
        }
        Write-Log "Plan built: $($script:Plan.Count) OU(s) to create (1 top-level + $($script:Plan.Count - 1) nested)." -Level PASS

        # ==================================================================================
        # REVIEW AND CONFIRM
        # ==================================================================================
        Write-Stage -Number 5 -Text 'Reviewing the plan and waiting for your confirmation'
        Write-Section 'REVIEW THE PLAN AND CONFIRM'
        # Print the review screen (it is also written to the log).
        Write-LogRaw "Domain controller : $($adp['Server'])"
        Write-LogRaw "Copy from         : $srcDn"
        Write-LogRaw "Create under      : $ParentDN"
        Write-LogRaw "GPO links         : $(if ($WithGPLinks) { 'will be copied' } else { 'not copied' })"
        Write-LogRaw "Permissions (ACLs): $(if ($WithPermissions) { 'explicit delegated permissions will be copied' } else { 'not copied' })"
        Write-LogRaw 'Objects (users...): NOT copied - only OU containers are created'
        Write-LogRaw ''
        # Indented old -> new tree. The indentation shows how deep each OU is below the source root.
        foreach ($p in $script:Plan) {
            Write-LogRaw (("{0}{1}  ->  {2}" -f ('    ' * $p.Depth), $p.SourceName, $p.NewName)) 'White'
        }
        Write-LogRaw ''

        # Three ways through: -WhatIf (no prompt, nothing is created), interactive (must type YES), or -NoPrompt
        # (continues without asking).
        if ($WhatIfPreference) {
            Write-Log 'WhatIf mode: no confirmation needed and nothing will be created.' -Level WHATIF
        }
        elseif ($Interactive) {
            # Final gate before any change: the exact word YES (case-sensitive -cne). Anything else cancels and nothing
            # is created.
            $answer = Read-Host "Type YES (all caps) to create these $($script:Plan.Count) OU(s), anything else cancels"
            Write-Log "Operator typed: '$answer'" -Level INPUT
            if ($answer -cne 'YES') {
                Write-Log 'Cancelled by operator. No changes were made.' -Level WARN
                foreach ($p in $script:Plan) { $p.Status = 'Cancelled' }
                $outcome = 'CANCELLED BY OPERATOR (nothing created)'
                $script:LastRunOk = $true
                return
            }
        }
        else { Write-Log '-NoPrompt: proceeding without a confirmation question.' -Level INFO }

        # Manifest for undo: one file per copy run, rewritten after every creation.
        $runStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $script:ManifestInfo = @{
            RunStamp = $runStamp; Operator = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            Computer = $env:COMPUTERNAME; Server = [string]$adp['Server']; SourceDn = $srcDn; NewRootDn = $newRootDn
        }
        # A -WhatIf run creates nothing, so it gets no manifest file.
        if (-not $WhatIfPreference) {
            $script:ManifestFile = Join-Path $script:LogDir ("{0}_{1}_Manifest.json" -f $script:ScriptName, $runStamp)
            Write-Log "Undo manifest for this run: $($script:ManifestFile)" -Level INFO
        }

        # ==================================================================================
        # CREATE (parents first). Any failure stops the run.
        # ==================================================================================
        Write-Stage -Number 6 -Text 'Creating the OUs (parents first)'
        Write-Section 'CREATE THE OUs (parents first; the first failure stops the run)'
        # $done drives the progress bar, $failed stops further creation after the first error, and $warnCount counts OUs
        # created with attribute warnings.
        $total = $script:Plan.Count
        $done = 0
        $failed = $false
        $warnCount = 0

        # Main creation loop. The plan is already in parent-first order, so every OU's parent exists before the OU
        # itself is created.
        foreach ($p in $script:Plan) {
            $done++
            Write-Progress -Activity 'Copying OU structure' -Status "($done of $total) $($p.NewDn)" -PercentComplete ([int](($done - 1) / $total * 100))
            Write-Log "[$done/$total] Creating $($p.NewDn)   (copy of $($p.SourceDn))" -Level STEP

            if ($failed) { $p.Status = 'Skipped'; $p.Detail = 'Skipped because an earlier OU failed'; continue }

            # $attempted / $createdOk tell the catch block whether the New-ADOrganizationalUnit command was reached and
            # whether it finished (see the "did the failed create actually succeed" check below).
            $attempted = $false
            $createdOk = $false
            try {
                # Dynamic re-check right before the change: things can move between the pre-checks and now.
                if (-not (Test-ADObjectExists -Dn $p.NewParentDn -Purpose 'parent must exist right now')) {
                    if ($WhatIfPreference -and $p.Index -gt 1) { <# parent only exists in the simulation #> }
                    else { Invoke-Fatal "Parent container no longer exists: $($p.NewParentDn)" }
                }
                if (Test-ADObjectExists -Dn $p.NewDn -Purpose 'new OU must NOT exist yet') { Invoke-Fatal "$($p.NewDn) already exists (created by someone/something else since the pre-check)." }

                if (-not $PSCmdlet.ShouldProcess($p.NewDn, 'Create organizational unit')) {
                    $p.Status = 'WhatIf'
                    Write-Log "Would create $($p.NewDn)" -Level WHATIF
                    continue
                }

                # --- Create the OU itself (name, location, protection flag) ---
                # $src2 = the source OU object (with its attributes) that this new OU is copied from.
                $src2 = $p.SourceObject
                $protect = $false
                if ($src2.PSObject.Properties.Name -contains 'ProtectedFromAccidentalDeletion') { $protect = [bool]$src2.ProtectedFromAccidentalDeletion }
                # Plain variables for the script block below (script blocks read variables from this scope).
                $newName = $p.NewName; $newParent = $p.NewParentDn
                $attempted = $true
                $newOu = Invoke-ADCommand `
                    -Display ("New-ADOrganizationalUnit -Name {0} -Path {1} -ProtectedFromAccidentalDeletion `${2} -PassThru{3}" -f (Format-Quoted $newName), (Format-Quoted $newParent), $protect.ToString().ToLower(), (Get-ServerText)) `
                    -Action { New-ADOrganizationalUnit -Name $newName -Path $newParent -ProtectedFromAccidentalDeletion $protect -PassThru @adp -ErrorAction Stop } `
                    -Describe { param($x) "created $($x.DistinguishedName)  ObjectGUID $($x.ObjectGUID)" }
                $createdOk = $true
                # Record the new OU's GUID in the manifest immediately. Undo depends on it.
                $guidText = [string]$newOu.ObjectGUID
                $entry = [pscustomobject]@{
                    Index = $p.Index; SourceDn = $p.SourceDn; NewDn = $p.NewDn; ObjectGuid = $guidText
                    CreatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); Note = ''; UndoStatus = ''; UndoAt = ''
                }
                $script:Created.Add($entry)
                $p.Status = 'Created'
                $p.Guid = $guidText
                # Write the manifest to disk NOW (before copying attributes) so a crash after this point still leaves an
                # undo record.
                Save-Manifest
                Write-Log "Created $($p.NewDn)  (recorded in the undo manifest)" -Level OK

                # --- Copy optional attributes. Failures here are warnings, not fatal; the OU already exists. ---
                $propWarnings = @()
                foreach ($prop in 'Description', 'ManagedBy', 'StreetAddress', 'City', 'State', 'PostalCode', 'Country') {
                    $value = $null
                    if ($src2.PSObject.Properties.Name -contains $prop) { $value = $src2.$prop }
                    # Nothing to copy when the source attribute is empty.
                    if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) { continue }
                    try {
                        # Splat a one-entry hashtable so the property name can be a variable (it becomes e.g.
                        # -Description 'text').
                        $setArgs = @{ $prop = $value }
                        $null = Invoke-ADCommand -Display ("Set-ADOrganizationalUnit -Identity {0} -{1} {2}{3}" -f (Format-Quoted $p.NewDn), $prop, (Format-Quoted ([string]$value)), (Get-ServerText)) `
                            -Action { Set-ADOrganizationalUnit -Identity $p.NewDn @setArgs @adp -ErrorAction Stop }
                    }
                    catch {
                        $propWarnings += $prop
                        Write-Log "Could not copy '$prop' to $($p.NewDn): $($_.Exception.Message)" -Level WARN
                    }
                }

                # --- Optional GPO links / Block Inheritance ---
                if ($WithGPLinks) {
                    try {
                        $replace = @{}
                        # gPLink = the list of linked GPOs; gPOptions = 1 means Block Inheritance. Only attributes that
                        # actually have a value are replaced.
                        if ($src2.PSObject.Properties.Name -contains 'gPLink' -and -not [string]::IsNullOrWhiteSpace([string]$src2.gPLink)) { $replace['gPLink'] = [string]$src2.gPLink }
                        if ($src2.PSObject.Properties.Name -contains 'gPOptions' -and $null -ne $src2.gPOptions -and [int]$src2.gPOptions -ne 0) { $replace['gPOptions'] = [int]$src2.gPOptions }
                        if ($replace.Count -gt 0) {
                            $replaceText = (($replace.GetEnumerator() | ForEach-Object { "$($_.Key)=$(Format-Quoted ([string]$_.Value))" }) -join '; ')
                            $null = Invoke-ADCommand -Display ("Set-ADObject -Identity {0} -Replace @{{{1}}}{2}" -f (Format-Quoted $p.NewDn), $replaceText, (Get-ServerText)) `
                                -Action { Set-ADObject -Identity $p.NewDn -Replace $replace @adp -ErrorAction Stop }
                        }
                        else { Write-Log 'Source OU has no GPO links / inheritance setting to copy.' -Level INFO }
                    }
                    catch {
                        $propWarnings += 'GPLinks'
                        Write-Log "Could not copy GPO links to $($p.NewDn): $($_.Exception.Message)" -Level WARN
                    }
                }

                # --- Extra informational attributes (same idea as above: failures are warnings only) ---
                # These can hold several values (for example seeAlso), so each is written with -Replace as an array.
                foreach ($prop in 'postOfficeBox', 'seeAlso', 'businessCategory', 'telephoneNumber', 'facsimileTelephoneNumber', 'physicalDeliveryOfficeName', 'displayName') {
                    $value = $null
                    if ($src2.PSObject.Properties.Name -contains $prop) { $value = $src2.$prop }
                    if ($null -eq $value -or @($value).Count -eq 0 -or [string]::IsNullOrWhiteSpace([string]@($value)[0])) { continue }
                    try {
                        $replaceOne = @{ $prop = @($value) }
                        $null = Invoke-ADCommand -Display ("Set-ADObject -Identity {0} -Replace @{{{1}={2}}}{3}" -f (Format-Quoted $p.NewDn), $prop, (Format-Quoted ((@($value) | ForEach-Object { [string]$_ }) -join '; ')), (Get-ServerText)) `
                            -Action { Set-ADObject -Identity $p.NewDn -Replace $replaceOne @adp -ErrorAction Stop }
                    }
                    catch {
                        $propWarnings += $prop
                        Write-Log "Could not copy '$prop' to $($p.NewDn): $($_.Exception.Message)" -Level WARN
                    }
                }

                # --- Delegated permissions (done LAST so the permissions being copied can never block the steps above) ---
                # What is copied: the EXPLICIT permission entries (ACEs) of the source OU and its "block inheritance" setting.
                # What is not: entries the source inherited from ITS parent - the new OU gets the entries inherited from
                # ITS new parent instead, which is what it should have.
                if ($WithPermissions) {
                    try {
                        $srcSd = $null
                        if ($src2.PSObject.Properties.Name -contains 'nTSecurityDescriptor') { $srcSd = $src2.nTSecurityDescriptor }
                        if ($null -eq $srcSd) { throw 'the source OU permissions could not be read (no nTSecurityDescriptor returned)' }
                        $newDnForSd = $p.NewDn
                        # Read the new OU's current security descriptor (defaults + what it inherits from its new parent).
                        $newObj = Invoke-ADCommand -Display "Get-ADObject -Identity $(Format-Quoted $newDnForSd) -Properties nTSecurityDescriptor$(Get-ServerText)" `
                            -Action { Get-ADObject -Identity $newDnForSd -Properties nTSecurityDescriptor @adp -ErrorAction Stop } `
                            -Describe { param($x) "read the permissions of the new OU" }
                        $newSd = $newObj.nTSecurityDescriptor
                        $sidType = [System.Security.Principal.SecurityIdentifier]
                        # Remove the new OU's own explicit entries (the creation defaults), then add the source's explicit entries.
                        # GetAccessRules($true, $false, ...) = explicit entries only, never inherited ones.
                        foreach ($rule in @($newSd.GetAccessRules($true, $false, $sidType))) { [void]$newSd.RemoveAccessRuleSpecific($rule) }
                        $srcRules = @($srcSd.GetAccessRules($true, $false, $sidType))
                        foreach ($rule in $srcRules) { $newSd.AddAccessRule($rule) }
                        # Copy the 'block inheritance' permission setting (true = the OU ignores permissions from its parent).
                        $newSd.SetAccessRuleProtection([bool]$srcSd.AreAccessRulesProtected, $false)
                        $null = Invoke-ADCommand -Display "Set-ADObject -Identity $(Format-Quoted $newDnForSd) -Replace @{nTSecurityDescriptor=<$($srcRules.Count) explicit permission entries copied from the source; permission inheritance blocked = $([bool]$srcSd.AreAccessRulesProtected)>}$(Get-ServerText)" `
                            -Action { Set-ADObject -Identity $newDnForSd -Replace @{ nTSecurityDescriptor = $newSd } @adp -ErrorAction Stop } `
                            -Describe { param($x) "permissions applied" }
                        Write-Log "Copied $($srcRules.Count) explicit permission entr$(if ($srcRules.Count -eq 1) { 'y' } else { 'ies' }) to $($p.NewDn)." -Level OK
                    }
                    catch {
                        $propWarnings += 'Permissions'
                        Write-Log "Could not copy permissions to $($p.NewDn): $($_.Exception.Message)" -Level WARN
                    }
                }

                # The OU exists but some attributes did not copy: mark it CreatedWithWarnings (this is not a failure).
                if ($propWarnings.Count -gt 0) {
                    $p.Status = 'CreatedWithWarnings'
                    $p.Detail = 'Attributes not copied: ' + ($propWarnings -join ', ')
                    $warnCount++
                }
            }
            catch {
                # Fail-fast: remember the failure so the loop skips the remaining OUs (they are marked Skipped) instead
                # of building a half-correct tree.
                $failed = $true
                $p.Status = 'Failed'
                $p.Detail = $_.Exception.Message
                Write-Log "Failed at $($p.NewDn): $($_.Exception.Message)" -Level ERROR
                Write-Log 'Stopping. The remaining OUs will NOT be created and nothing will be forced.' -Level ERROR

                # If the create command itself errored, the OU may still have been made (e.g. timeout after the DC committed it).
                # Check, and if it is there, record it so Undo can remove it.
                if ($attempted -and -not $createdOk) {
                    try {
                        $ghost = Invoke-ADCommand -Display "Get-ADObject -Identity $(Format-Quoted $p.NewDn)$(Get-ServerText)    # did the failed create actually succeed?" `
                            -Action { Get-ADObject -Identity $p.NewDn @adp -ErrorAction Stop } -NotFoundIsOk `
                            -Describe { param($x) "EXISTS, ObjectGUID $($x.ObjectGUID)" }
                        if ($ghost) {
                            $script:Created.Add([pscustomobject]@{
                                    Index = $p.Index; SourceDn = $p.SourceDn; NewDn = $p.NewDn; ObjectGuid = [string]$ghost.ObjectGUID
                                    CreatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); Note = 'Create command reported an error but the OU exists; recorded so it can be undone'; UndoStatus = ''; UndoAt = ''
                                })
                            $p.Guid = [string]$ghost.ObjectGUID
                            $p.Detail += '  (the OU does exist on the DC and was added to the undo manifest)'
                            Save-Manifest
                        }
                    }
                    catch { Write-Log "Could not confirm whether $($p.NewDn) exists: $($_.Exception.Message)" -Level WARN }
                }
            }
        }
        Write-Progress -Activity 'Copying OU structure' -Completed

        # Escalate to the outer catch, which reports what was created and offers Undo.
        if ($failed) { Invoke-Fatal 'The copy stopped early because of the error above. See the run summary for what was and was not created.' }

        # ==================================================================================
        # VERIFY
        # ==================================================================================
        if (-not $WhatIfPreference) {
            Write-Stage -Number 7 -Text 'Verifying that every new OU exists'
            Write-Section 'VERIFY THAT EVERY NEW OU EXISTS'
            # Independent proof: look every created OU up again on the DC.
            $verified = 0
            foreach ($e in $script:Created) {
                if (Test-ADObjectExists -Dn $e.NewDn -Purpose 'verify after create') { $verified++ }
                else { Write-Log "Verification failed: $($e.NewDn) was reported created but cannot be found." -Level ERROR }
            }
            if ($verified -ne $total) { Invoke-Fatal "Verification mismatch: expected $total OUs, found $verified." }
            Write-Log "Verified $verified of $total new OU(s) exist on $($adp['Server'])." -Level PASS
            if ($warnCount -gt 0) { Write-Log "$warnCount OU(s) were created with attribute warnings (see the log above)." -Level WARN }
            Write-Log 'Reminder: no users/computers/groups were copied. Auditing entries (SACL) and OU owners are not copied; check the log for any permission warnings.' -Level INFO
            $outcome = if ($warnCount -gt 0) { 'SUCCESS (with attribute warnings)' } else { 'SUCCESS' }
        }
        else { $outcome = 'WHAT-IF (nothing was created)' }
        $script:LastRunOk = $true
    }
    catch {
        Write-Progress -Activity 'Copying OU structure' -Completed
        $msg = $_.Exception.Message
        # Deliberate stops (Invoke-Fatal) show just their message; anything else is unexpected, so the stack trace is
        # logged too.
        if ($msg -like 'FATAL:*') { Write-Log $msg -Level FATAL }
        else {
            Write-Log "Unexpected error: $msg" -Level FATAL
            Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR
        }

        # If some OUs were created before the failure, list them and offer to undo (the manifest already records them).
        if ($script:Created -and $script:Created.Count -gt 0 -and -not $WhatIfPreference) {
            $createdCount = $script:Created.Count
            Write-Section 'FAILURE HANDLING - OFFER TO UNDO'
            Write-Log "$createdCount OU(s) were created before the stop:" -Level WARN
            foreach ($c in $script:Created) { Write-LogRaw "   $($c.NewDn)" 'Yellow' }
            if ($script:ManifestFile) { Write-Log "Undo manifest: $($script:ManifestFile)" -Level INFO }

            # Undo runs automatically with -RollbackOnFailure, or when the operator types UNDO; otherwise the OUs stay
            # in place for review.
            $doUndo = $false
            if ($WithRollback) { $doUndo = $true; Write-Log '-RollbackOnFailure was set: undoing automatically.' -Level INFO }
            elseif ($Interactive) {
                $ans = Read-Host "Type UNDO to remove the $createdCount OU(s) that were just created, or press Enter to keep them for review"
                Write-Log "Operator typed: '$ans'" -Level INPUT
                if ($ans -ceq 'UNDO') { $doUndo = $true }
            }
            if ($doUndo) {
                try { Invoke-OUUndo -Items $script:Created.ToArray() -Reason 'The copy run failed part-way' -Interactive $false -AlreadyConfirmed $true -WhatIf:$false }
                catch { Write-Log "The undo itself failed: $($_.Exception.Message)" -Level FATAL }
                # Reflect the undo result in the plan so the run summary and the CSV show 'RolledBack (...)'.
                foreach ($e in $script:Created) {
                    $pp = @($script:Plan | Where-Object { $_.NewDn -eq $e.NewDn })
                    if ($pp.Count -gt 0 -and $e.UndoStatus) { $pp[0].Status = "RolledBack ($($e.UndoStatus))" }
                }
                $outcome = 'FAILED - created OUs were rolled back (see undo summary)'
            }
            else {
                Write-Log 'The OUs were LEFT IN PLACE. Review them in ADUC, or choose Undo from the menu (or run with -Undo) and pick the manifest above.' -Level WARN
                $outcome = 'FAILED - created OUs were left in place (undo available)'
            }
        }
        else { Write-Log 'No changes were made to AD.' -Level INFO; $outcome = 'FAILED - no changes were made' }
        $script:LastRunOk = $false
    }
    finally {
        Write-Progress -Id 2 -Activity 'Copy OU structure - overall progress' -Completed
        # Summary + results CSV for this run (even for failures/cancellations) so there is always a record.
        if ($script:Plan -and $script:Plan.Count -gt 0) { Write-RunSummary -Outcome $outcome }
        if ($script:Plan -and $script:Plan.Count -gt 0 -and $script:CsvFile) {
            try {
                $script:Plan | Select-Object Index, SourceDn, NewDn, Status, Guid, Detail |
                    Export-Csv -Path $script:CsvFile -NoTypeInformation -Append -Encoding UTF8 -WhatIf:$false -ErrorAction Stop
                Write-Log "Results CSV     : $($script:CsvFile)" -Level INFO
            }
            catch { Write-Log "Could not write results CSV: $($_.Exception.Message)" -Level WARN }
        }
    }
}

# ----------------------------------------------------------------------------------------------
# SELF-TEST (creates TEMPORARY test OUs, copies them with the real copy code, verifies, then cleans up)
# ----------------------------------------------------------------------------------------------
function Get-AclSignature {
    <# Turns the EXPLICIT permission entries (ACEs) of a security descriptor into a sorted list of text lines, one per entry
       (who | rights | allow/deny | inheritance | object type | inherited object type). Two OUs have the same delegation when
       their lists are identical. Inherited entries are left out on purpose: they depend on the parent, not on the OU. #>
    param([Parameter(Mandatory)]$SecurityDescriptor)
    $sidType = [System.Security.Principal.SecurityIdentifier]
    $lines = @($SecurityDescriptor.GetAccessRules($true, $false, $sidType) | ForEach-Object {
            '{0}|{1}|{2}|{3}|{4}|{5}' -f $_.IdentityReference.Value, $_.ActiveDirectoryRights, $_.AccessControlType, $_.InheritanceType, $_.ObjectType, $_.InheritedObjectType
        })
    return @($lines | Sort-Object)
}

function Invoke-SelfTest {
    <#
        Proves the copy logic works in YOUR domain before a production copy. It makes real but TEMPORARY changes in AD:
          1. creates a small test OU tree (names start with ZZ_SelfTest) with known descriptions, address fields, protection
             flags, block-inheritance, GPO option and explicit delegated permissions
          2. runs the normal Invoke-OUCopy on it (same code path as a real copy, with renamed nested OUs)
          3. compares source and copy attribute by attribute and permission by permission (every check is logged and saved
             to a CSV)
          4. removes both test trees again (safe undo by ObjectGUID; or leaves them if the operator types KEEP)
        Not covered: GPO links (a test GPO would have to be created) and auditing entries (SACL).
    #>
    [CmdletBinding()]
    param([string]$ParentDN, [bool]$Interactive = $true)

    $script:LastRunOk = $false
    $adp = $script:AdParams
    # A -WhatIf run cannot self-test: nothing would be created, so there would be nothing to compare.
    if ($WhatIfPreference) {
        Write-Log 'The self-test must really create (and then remove) temporary OUs, so it cannot run with -WhatIf. Run it without -WhatIf.' -Level WARN
        return
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $srcRootName = "ZZ_SelfTest_Source_$stamp"
    $copyRootName = "ZZ_SelfTest_Copy_$stamp"
    $srcCreated = New-Object System.Collections.Generic.List[object]   # test source OUs (manifest-style entries, used for cleanup)
    $copyCreated = @()                                                  # OUs created by the copy step (used for cleanup)
    $results = New-Object System.Collections.Generic.List[object]       # every check, for the log summary and the CSV
    $srcManifest = Join-Path $script:LogDir ("{0}_{1}_SelfTestSource_Manifest.json" -f $script:ScriptName, $stamp)
    $checksCsv = Join-Path $script:LogDir ("{0}_{1}_SelfTest_Checks.csv" -f $script:ScriptName, $stamp)
    $testPassed = $false
    $cleanupOk = $true
    $keep = $false

    try {
        # ---------------------------------------------------------------- plan + confirmation (no changes yet)
        Write-Section 'SELF-TEST - PLAN (nothing has been changed yet)'
        $parent = $ParentDN
        if ([string]::IsNullOrWhiteSpace($parent)) {
            if ($Interactive) {
                $typed = Read-Host "Where should the temporary test OUs be created? Press Enter for the domain root ($($script:DomainDn)), or type a full DN"
                Write-Log "Operator answered: self-test location  =>  '$typed'" -Level INPUT
                if (-not [string]::IsNullOrWhiteSpace($typed)) { $parent = $typed.Trim() }
            }
        }
        if ([string]::IsNullOrWhiteSpace($parent)) { $parent = $script:DomainDn }
        $parent = ([string]$parent).Trim()
        if (-not (Test-ADObjectExists -Dn $parent -Purpose 'self-test location must exist')) { Invoke-Fatal "The self-test location does not exist: $parent" }
        Write-Log "Test OUs will be created under: $parent" -Level INFO
        Write-LogRaw "  Test source tree : $srcRootName  (with Child-A > Grandchild-A1, and Child-B)"
        Write-LogRaw "  Test copy        : $copyRootName  (nested OUs renamed to Copy-A, Copy-A1, Copy-B)"
        Write-LogRaw '  What is checked  : names, description, address fields, phone, protection flag, GPO option (block inheritance),'
        Write-LogRaw '                     explicit delegated permissions and the permission-inheritance block, for every OU'
        Write-LogRaw '  Clean-up         : both test trees are removed at the end (you can choose to keep them)'
        Write-LogRaw '  Not covered      : GPO links (no test GPO is created) and auditing entries (SACL)'
        Write-LogRaw ''
        if ($Interactive) {
            $answer = Read-Host 'This creates TEMPORARY OUs in Active Directory. Type TEST (all caps) to continue, anything else cancels'
            Write-Log "Operator typed: '$answer'" -Level INPUT
            if ($answer -cne 'TEST') { Write-Log 'Self-test cancelled. No changes were made.' -Level WARN; $script:LastRunOk = $true; return }
        }
        else { Write-Log '-NoPrompt: the self-test continues without a confirmation question.' -Level INFO }

        # ---------------------------------------------------------------- step 1: create the test source tree
        Write-Section 'SELF-TEST - CREATE THE TEST SOURCE TREE (temporary OUs with known settings)'
        # One entry per test OU. Key = short id, Parent = key of the parent OU (none = the test location).
        # Ace   = one explicit delegated permission to add (well-known BUILTIN groups, read-only rights, so the test is harmless).
        # Block = turn on 'block permission inheritance'.  Extra = extra attributes written with Set-ADObject -Replace.
        $specs = @(
            @{ Key = 'Root'; Name = $srcRootName; Parent = $null; Protect = $true; Desc = 'Copy-OUStructure self-test source (temporary)'
                AdSet = @{ StreetAddress = '1 Test Street'; City = 'Testville'; State = 'TN'; PostalCode = '38103'; Country = 'US' }
                Extra = @{ telephoneNumber = '555-0100' }
                Ace = @{ Sid = 'S-1-5-32-548'; Rights = 'ListChildren'; Inherit = 'All' }; Block = $false },
            @{ Key = 'A'; Name = 'Child-A'; Parent = 'Root'; Protect = $false; Desc = 'Self-test child A'
                AdSet = @{ City = 'Child City A' }; Extra = @{}
                Ace = @{ Sid = 'S-1-5-32-549'; Rights = 'ReadProperty'; Inherit = 'None' }; Block = $false },
            @{ Key = 'A1'; Name = 'Grandchild-A1'; Parent = 'A'; Protect = $false; Desc = 'Self-test grandchild A1'
                AdSet = @{}; Extra = @{}; Ace = $null; Block = $false },
            @{ Key = 'B'; Name = 'Child-B'; Parent = 'Root'; Protect = $true; Desc = 'Self-test child B (blocks inheritance, GPO option 1)'
                AdSet = @{}; Extra = @{ gPOptions = 1 }
                Ace = @{ Sid = 'S-1-5-32-550'; Rights = 'ListChildren'; Inherit = 'None' }; Block = $true }
        )
        # Writes the source manifest after every creation so Undo (menu option 2) can always clean up the test OUs.
        $script:Created = $srcCreated
        $script:ManifestFile = $srcManifest
        $script:ManifestInfo = @{ RunStamp = $stamp; Operator = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            Computer = $env:COMPUTERNAME; Server = [string]$adp['Server']; SourceDn = '(self-test source tree)'; NewRootDn = "OU=$srcRootName,$parent" }
        Write-Log "Self-test source manifest: $srcManifest" -Level INFO
        $dnByKey = @{}
        $idx = 0
        foreach ($spec in $specs) {
            $idx++
            $nm = [string]$spec.Name
            $pth = $parent
            if ($spec.Parent) { $pth = [string]$dnByKey[$spec.Parent] }
            $desc = [string]$spec.Desc
            $prot = [bool]$spec.Protect
            Write-Log "[$idx/$($specs.Count)] Creating test OU $nm" -Level STEP
            $ou = Invoke-ADCommand -Display ("New-ADOrganizationalUnit -Name {0} -Path {1} -Description {2} -ProtectedFromAccidentalDeletion `${3} -PassThru{4}" -f (Format-Quoted $nm), (Format-Quoted $pth), (Format-Quoted $desc), $prot.ToString().ToLower(), (Get-ServerText)) `
                -Action { New-ADOrganizationalUnit -Name $nm -Path $pth -Description $desc -ProtectedFromAccidentalDeletion $prot -PassThru @adp -ErrorAction Stop } `
                -Describe { param($x) "created $($x.DistinguishedName)  ObjectGUID $($x.ObjectGUID)" }
            $dn = [string]$ou.DistinguishedName
            $dnByKey[$spec.Key] = $dn
            $srcCreated.Add([pscustomobject]@{ Index = $idx; SourceDn = '(self-test)'; NewDn = $dn; ObjectGuid = [string]$ou.ObjectGUID
                    CreatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); Note = 'self-test source OU'; UndoStatus = ''; UndoAt = '' })
            Save-Manifest
            # Address fields (Set-ADOrganizationalUnit parameters).
            if ($spec.AdSet.Count -gt 0) {
                $setArgs = $spec.AdSet
                $null = Invoke-ADCommand -Display ("Set-ADOrganizationalUnit -Identity {0} {1}{2}" -f (Format-Quoted $dn), (($spec.AdSet.GetEnumerator() | ForEach-Object { "-$($_.Key) $(Format-Quoted ([string]$_.Value))" }) -join ' '), (Get-ServerText)) `
                    -Action { Set-ADOrganizationalUnit -Identity $dn @setArgs @adp -ErrorAction Stop }
            }
            # Other attributes (phone, GPO option).
            if ($spec.Extra.Count -gt 0) {
                $repArgs = $spec.Extra
                $null = Invoke-ADCommand -Display ("Set-ADObject -Identity {0} -Replace @{{{1}}}{2}" -f (Format-Quoted $dn), (($spec.Extra.GetEnumerator() | ForEach-Object { "$($_.Key)=$(Format-Quoted ([string]$_.Value))" }) -join '; '), (Get-ServerText)) `
                    -Action { Set-ADObject -Identity $dn -Replace $repArgs @adp -ErrorAction Stop }
            }
            # Delegated permission + optional block of permission inheritance.
            if ($spec.Ace -or $spec.Block) {
                $o2 = Invoke-ADCommand -Display "Get-ADObject -Identity $(Format-Quoted $dn) -Properties nTSecurityDescriptor$(Get-ServerText)" `
                    -Action { Get-ADObject -Identity $dn -Properties nTSecurityDescriptor @adp -ErrorAction Stop } -Describe { param($x) 'read the permissions of the test OU' }
                $sd = $o2.nTSecurityDescriptor
                $aceText = 'no explicit permission added'
                if ($spec.Ace) {
                    $sid = New-Object System.Security.Principal.SecurityIdentifier($spec.Ace.Sid)
                    $rule = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($sid, [System.DirectoryServices.ActiveDirectoryRights]$spec.Ace.Rights, [System.Security.AccessControl.AccessControlType]::Allow, [System.DirectoryServices.ActiveDirectorySecurityInheritance]$spec.Ace.Inherit)
                    $sd.AddAccessRule($rule)
                    $aceText = "added Allow $($spec.Ace.Rights) for $($spec.Ace.Sid), inheritance $($spec.Ace.Inherit)"
                }
                if ($spec.Block) { $sd.SetAccessRuleProtection($true, $false); $aceText += '; permission inheritance BLOCKED' }
                $null = Invoke-ADCommand -Display "Set-ADObject -Identity $(Format-Quoted $dn) -Replace @{nTSecurityDescriptor=<$aceText>}$(Get-ServerText)" `
                    -Action { Set-ADObject -Identity $dn -Replace @{ nTSecurityDescriptor = $sd } @adp -ErrorAction Stop } -Describe { param($x) 'permissions applied' }
            }
            Write-Log "Test OU ready: $dn" -Level OK
        }

        # ---------------------------------------------------------------- step 2: run the REAL copy
        Write-Section 'SELF-TEST - RUN THE REAL COPY ON THE TEST TREE'
        $srcRootDn = [string]$dnByKey['Root']
        $nested = @{ 'Child-A' = 'Copy-A'; 'Grandchild-A1' = 'Copy-A1'; 'Child-B' = 'Copy-B' }
        Write-Log "Calling the normal copy code: $srcRootDn  ->  $copyRootName (under $parent)" -Level INFO
        Invoke-OUCopy -SourceName $srcRootDn -NewRootName $copyRootName -ParentDN $parent -NestedMap $nested `
            -Interactive $false -WithGPLinks $true -WithPermissions $true -WithRollback $false -WhatIf:$false
        $copyOk = $script:LastRunOk
        # .ToArray() instead of @(...): on this PowerShell build @() over these generic lists fails with 'Argument types do not match'.
        $plan = $script:Plan.ToArray()
        $copyCreated = $script:Created.ToArray()
        if (-not $copyOk) { Write-Log 'The copy step reported a failure. The checks below only cover what was created.' -Level ERROR }

        # ---------------------------------------------------------------- step 3: compare source and copy
        Write-Section 'SELF-TEST - VERIFY THE COPY AGAINST THE SOURCE (every check is logged)'
        # One check = one line in the log and one row in the CSV. -ceq: exact (case-sensitive) comparison.
        $addCheck = {
            param($Obj, $Check, $Expected, $Actual)
            $e = [string]$Expected; $a = [string]$Actual
            $ok = ($e -ceq $a)
            $results.Add([pscustomobject]@{ Time = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); OU = $Obj; Check = $Check; Expected = $e; Actual = $a; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }) })
            if ($ok) { Write-Log ("[{0}] {1}: expected '{2}'  actual '{3}'" -f $Obj, $Check, $e, $a) -Level PASS }
            else { Write-Log ("[{0}] {1}: expected '{2}'  actual '{3}'  <-- MISMATCH" -f $Obj, $Check, $e, $a) -Level ERROR }
        }
        # Safe property reader: AD omits attributes that have no value, and strict mode would throw on a missing property.
        $getp = { param($o, $n) if ($o.PSObject.Properties.Name -contains $n) { $o.$n } else { $null } }
        $cmpProps = @('Description', 'StreetAddress', 'City', 'State', 'PostalCode', 'Country', 'telephoneNumber', 'ProtectedFromAccidentalDeletion', 'gPOptions', 'nTSecurityDescriptor')
        & $addCheck 'Whole copy' 'Copy step finished without failure' 'True' $copyOk
        & $addCheck 'Whole copy' 'Number of OUs created' $specs.Count $plan.Count
        foreach ($pp in $plan) {
            $label = [string]$pp.NewName
            if ($pp.Status -notin 'Created', 'CreatedWithWarnings') { & $addCheck $label 'OU was created' 'Created' $pp.Status; continue }
            $srcDnX = [string]$pp.SourceDn; $newDnX = [string]$pp.NewDn
            $s = Invoke-ADCommand -Display "Get-ADOrganizationalUnit -Identity $(Format-Quoted $srcDnX) -Properties $($cmpProps -join ',')$(Get-ServerText)" `
                -Action { Get-ADOrganizationalUnit -Identity $srcDnX -Properties $cmpProps @adp -ErrorAction Stop } -Describe { param($x) 'read the test source OU' }
            $c = Invoke-ADCommand -Display "Get-ADOrganizationalUnit -Identity $(Format-Quoted $newDnX) -Properties $($cmpProps -join ',')$(Get-ServerText)" `
                -Action { Get-ADOrganizationalUnit -Identity $newDnX -Properties $cmpProps @adp -ErrorAction Stop } -Describe { param($x) 'read the copied OU' }
            & $addCheck $label 'OU name' $pp.NewName $c.Name
            foreach ($prop in 'Description', 'StreetAddress', 'City', 'State', 'PostalCode', 'Country', 'telephoneNumber') {
                & $addCheck $label $prop (& $getp $s $prop) (& $getp $c $prop)
            }
            & $addCheck $label 'ProtectedFromAccidentalDeletion' (& $getp $s 'ProtectedFromAccidentalDeletion') (& $getp $c 'ProtectedFromAccidentalDeletion')
            $sg = 0; if ($null -ne (& $getp $s 'gPOptions')) { $sg = [int](& $getp $s 'gPOptions') }
            $cg = 0; if ($null -ne (& $getp $c 'gPOptions')) { $cg = [int](& $getp $c 'gPOptions') }
            & $addCheck $label 'gPOptions (GPO block inheritance)' $sg $cg
            $sSd = & $getp $s 'nTSecurityDescriptor'; $cSd = & $getp $c 'nTSecurityDescriptor'
            if ($null -eq $sSd -or $null -eq $cSd) { & $addCheck $label 'Permissions readable' 'both readable' "source=$($null -ne $sSd) copy=$($null -ne $cSd)"; continue }
            $sSig = @(Get-AclSignature -SecurityDescriptor $sSd)
            $cSig = @(Get-AclSignature -SecurityDescriptor $cSd)
            & $addCheck $label 'Number of explicit permission entries' $sSig.Count $cSig.Count
            & $addCheck $label 'Explicit permission entries (who|rights|type|inheritance|object)' ($sSig -join ' ;; ') ($cSig -join ' ;; ')
            & $addCheck $label 'Permission inheritance blocked' $sSd.AreAccessRulesProtected $cSd.AreAccessRulesProtected
            # Sanity: the test is only meaningful if the source really had the permission we planted.
            if ($pp.SourceDn -eq $srcRootDn) {
                & $addCheck $label 'Sanity: planted permission exists on the source' 'True' (($sSig -join ' ') -match 'S-1-5-32-548')
            }
        }
        $failed = @($results | Where-Object { $_.Result -ne 'PASS' })
        try { $results | Export-Csv -Path $checksCsv -NoTypeInformation -Encoding UTF8 -WhatIf:$false -ErrorAction Stop; Write-Log "Checks CSV: $checksCsv" -Level INFO }
        catch { Write-Log "Could not write the checks CSV: $($_.Exception.Message)" -Level WARN }
        Write-Section 'SELF-TEST - RESULT'
        Write-Log "$($results.Count - $failed.Count) of $($results.Count) checks passed." -Level INFO
        if ($failed.Count -eq 0) { $testPassed = $true; Write-Log 'SELF-TEST PASSED: the copy matched the source (attributes, protection, permissions).' -Level OK }
        else {
            Write-Log "SELF-TEST FAILED: $($failed.Count) check(s) did not match:" -Level ERROR
            foreach ($f in $failed) { Write-LogRaw ("   [{0}] {1}: expected '{2}' actual '{3}'" -f $f.OU, $f.Check, $f.Expected, $f.Actual) 'Red' }
            Write-Log 'Do NOT run a production copy until this is understood. Send me this log.' -Level WARN
        }
    }
    catch {
        $msg = $_.Exception.Message
        if ($msg -like 'FATAL:*') { Write-Log $msg -Level FATAL }
        else { Write-Log "Unexpected error in the self-test: $msg" -Level FATAL; Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR }
    }

    # ---------------------------------------------------------------- step 4: clean up (always offered if anything was created)
    if ($srcCreated.Count -gt 0 -or $copyCreated.Count -gt 0) {
        Write-Section 'SELF-TEST - CLEAN UP THE TEMPORARY TEST OUs'
        if ($Interactive) {
            $ans = Read-Host 'Press Enter to remove the temporary test OUs now, or type KEEP to leave them in AD so you can inspect them'
            Write-Log "Operator typed: '$ans'" -Level INPUT
            if ($ans.Trim() -ieq 'KEEP') { $keep = $true }
        }
        if ($keep) {
            Write-Log 'The test OUs were LEFT IN PLACE. Remove them later with the Undo menu option using these manifests:' -Level WARN
            Write-Log "  test source tree: $srcManifest" -Level INFO
            if ($script:ManifestFile -and $script:ManifestFile -ne $srcManifest) { Write-Log "  test copy       : $($script:ManifestFile)" -Level INFO }
            foreach ($e in $srcCreated) { Write-LogRaw "   $($e.NewDn)" 'Yellow' }
            foreach ($e in $copyCreated) { Write-LogRaw "   $($e.NewDn)" 'Yellow' }
        }
        else {
            # Copy tree first, then the source tree. Each uses the same safe undo as a real undo (by ObjectGUID, deepest first,
            # empty OUs only, never recursive).
            if ($copyCreated.Count -gt 0) {
                try {
                    Invoke-OUUndo -Items $copyCreated -Reason 'Self-test clean-up: the copied test tree' -Interactive $false -AlreadyConfirmed $true -WhatIf:$false
                    if (-not $script:LastRunOk) { $cleanupOk = $false }
                }
                catch { $cleanupOk = $false; Write-Log "Clean-up of the test copy failed: $($_.Exception.Message)" -Level ERROR; Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR }
            }
            if ($srcCreated.Count -gt 0) {
                try {
                    # Point the shared manifest variables back at the source-tree manifest so its undo results are recorded there.
                    $script:Created = $srcCreated
                    $script:ManifestFile = $srcManifest
                    Invoke-OUUndo -Items $srcCreated.ToArray() -Reason 'Self-test clean-up: the test source tree' -Interactive $false -AlreadyConfirmed $true -WhatIf:$false
                    if (-not $script:LastRunOk) { $cleanupOk = $false }
                }
                catch { $cleanupOk = $false; Write-Log "Clean-up of the test source failed: $($_.Exception.Message)" -Level ERROR; Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR }
            }
            if (-not $cleanupOk) { Write-Log 'Some test OUs could NOT be removed. Check the undo summary above and remove them in ADUC (names start with ZZ_SelfTest).' -Level WARN }
        }
    }
    $script:LastRunOk = ($testPassed -and $cleanupOk)
    Write-Section 'SELF-TEST - FINAL STATUS'
    if ($testPassed -and $cleanupOk) { Write-Log 'SELF-TEST PASSED and the test OUs were handled as chosen.' -Level OK }
    elseif ($testPassed) { Write-Log 'SELF-TEST PASSED, but clean-up needs attention (see above).' -Level WARN }
    else { Write-Log 'SELF-TEST DID NOT PASS (see the log above).' -Level ERROR }
}

# ----------------------------------------------------------------------------------------------
# MAIN MENU
# ----------------------------------------------------------------------------------------------
# ----------------------------------------------------------------------------------------------
# CREATE NEW (FRESH) OUs  -  brand-new OUs, not copies (added in v1.4.0)
# ----------------------------------------------------------------------------------------------
function Read-Count {
    <# Asks for a whole number between Min and Max. Repeats until the answer is valid. Every answer is logged as INPUT. #>
    param([Parameter(Mandatory)][string]$Prompt, [int]$Min = 0, [int]$Max = 50)
    while ($true) {
        $raw = Read-Host $Prompt
        Write-Log "Operator answered: $Prompt  =>  '$raw'" -Level INPUT
        $n = 0
        # [int]::TryParse so text like 'abc' or '2.5' is rejected instead of crashing.
        if ([int]::TryParse(([string]$raw).Trim(), [ref]$n) -and $n -ge $Min -and $n -le $Max) { return $n }
        Write-Log "Please enter a whole number from $Min to $Max." -Level WARN
    }
}

function Read-NewOUName {
    <#
        Asks for the name of ONE new OU and keeps asking until the name is valid, not already used by a sibling in this plan
        (-Taken) and does not already exist under -ParentDn in AD. With -CheckSimilar it also lists existing OUs with a similar name
        anywhere in the domain and lets the operator type C (create anyway) or a different name (re-checked from the start).
    #>
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [Parameter(Mandatory)][string]$ParentDn,
        [string[]]$Taken = @(),
        [switch]$CheckSimilar
    )
    # $name stays $null until a name is chosen; a name typed at the similar-name prompt is carried into the next pass.
    $name = $null
    while ($true) {
        if (-not $name) { $name = Read-ValidOUName -Prompt $Prompt -Taken $Taken }
        else {
            # Name typed at the similar-name prompt: run the same local checks as Read-ValidOUName does.
            $name = $name.Trim()
            $problem = Test-OUNameProblem -Name $name
            if ($problem) { Write-Log "'$name' is not valid: $problem." -Level WARN; $name = $null; continue }
            if ($Taken -contains $name) { Write-Log "'$name' is already used by another new OU at this level." -Level WARN; $name = $null; continue }
        }
        # Must not already exist at the destination.
        $dn = "OU=$name,$ParentDn"
        if (Test-ADObjectExists -Dn $dn -Purpose 'new OU must NOT already exist') {
            Write-Log "An object already exists at $dn. Pick a different name." -Level WARN
            $name = $null; continue
        }
        if ($CheckSimilar) {
            $similar = @()
            try { $similar = @(Find-SimilarOUs -Text $name) }
            catch { Write-Log "Could not search for similar OU names: $($_.Exception.Message). Continuing." -Level WARN }
            Write-Log "Similar-name check: $(@($similar).Count) existing OU(s) have a name containing '$name'." -Level INFO
            if (@($similar).Count -gt 0) {
                $shown = @($similar | Select-Object -First 25)
                Write-Log "Existing OUs already have names similar to '$name':" -Level WARN
                Write-OUMatchList -Shown $shown -Total $similar.Count -Text $name
                while ($true) {
                    $ans = Read-Host "Type C to create '$name' anyway, or type a different name to check again"
                    Write-Log "Operator answered: similar-name prompt  =>  '$ans'" -Level INPUT
                    if (-not [string]::IsNullOrWhiteSpace($ans)) { break }
                    Write-Log 'Please type C, or a different name.' -Level WARN
                }
                if ($ans.Trim() -ieq 'C') { Write-Log "Operator chose to create '$name' anyway." -Level INFO }
                else { $name = $ans.Trim(); Write-Log "Operator chose a different name: '$name'. Running the same checks on it." -Level INFO; continue }
            }
        }
        return $name
    }
}

function Invoke-OUCreateNew {
    <#
        Creates brand-new OUs (NOT copies). Stages: 1 choose where they go (domain root / inside one existing OU / inside several
        existing OUs) | 2 how many new OUs, their names, how many nested OUs under each and their names | 3 review + type YES |
        4 create | 5 verify.   Nesting is ONE level (new OU -> its nested OUs). Same safety model as the copy: nothing changes before
        YES, fail-fast, manifest after every creation (so Undo works), verification, run summary + results CSV.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([bool]$Interactive = $true, [bool]$WithRollback)

    # Reset per-run state (same as Invoke-OUCopy) so nothing leaks in from an earlier run in this session.
    $script:Created      = New-Object System.Collections.Generic.List[object]
    $script:Plan         = New-Object System.Collections.Generic.List[object]
    $script:LastRunOk    = $false
    $script:ManifestFile = $null
    $script:ManifestInfo = $null
    $adp = $script:AdParams
    $outcome = 'FAILED'
    $totalStages = 5

    try {
        Write-LogRaw ''
        Write-Log '##### NEW OPERATION: CREATE NEW OUs #####' -Level STEP
        if (-not $Interactive) { Invoke-Fatal 'Creating new OUs is interactive only (it asks for counts and names). Run it from the menu.' }
        $domainDn = $script:DomainDn
        if ([string]::IsNullOrWhiteSpace($domainDn)) { Invoke-Fatal 'The domain root DN is not known.' }

        # ==================================================================================
        # STAGE 1: where do the new OUs go?
        # ==================================================================================
        Write-Stage -Number 1 -Text 'Choosing where the new OUs will be created' -Total $totalStages
        Write-Section 'CHOOSE WHERE THE NEW OUs GO (no changes are made)'
        Write-Host ''
        Write-Host '  Where do you want the new OUs?' -ForegroundColor Cyan
        Write-Host "  [1] At the TOP LEVEL of the domain  ($domainDn)"
        Write-Host '  [2] Inside ONE existing OU'
        Write-Host '  [3] Inside SEVERAL existing OUs (the same questions are asked for each one)'
        $where = $null
        while ($true) {
            $w = Read-Host 'Choose 1, 2 or 3 (Enter = cancel)'
            Write-Log "Operator answered: where to create  =>  '$w'" -Level INPUT
            if ([string]::IsNullOrWhiteSpace($w)) { Write-Log 'Cancelled by operator. No changes were made.' -Level WARN; $outcome = 'CANCELLED BY OPERATOR (nothing created)'; $script:LastRunOk = $true; return }
            if ($w.Trim() -in @('1', '2', '3')) { $where = $w.Trim(); break }
            Write-Log 'Please enter 1, 2 or 3.' -Level WARN
        }

        # $parents = list of destination container DNs (a plain string list; nothing is read from AD for the domain root).
        $parents = New-Object System.Collections.Generic.List[string]
        if ($where -eq '1') { $parents.Add($domainDn) }
        else {
            $parentCount = 1
            if ($where -eq '3') { $parentCount = Read-Count -Prompt 'In how many different existing OUs do you want to create new OUs?' -Min 1 -Max 20 }
            for ($i = 1; $i -le $parentCount; $i++) {
                while ($true) {
                    $ans = Read-Host "Existing OU #$i of $parentCount : name or full DN (or type * to browse a list of ALL OUs)"
                    Write-Log "Operator answered: existing parent OU #$i  =>  '$ans'" -Level INPUT
                    if ([string]::IsNullOrWhiteSpace($ans)) { Invoke-Fatal 'No parent OU was entered.' }
                    # Same finder as the copy: handles names, DNs, the matching list and the * browser.
                    $po = Resolve-SourceOU -Identity $ans -Interactive $true -FromPrompt $true
                    $pdn = [string]$po.DistinguishedName
                    if ($parents.Contains($pdn)) { Write-Log "$pdn is already in the list. Choose a different OU." -Level WARN; continue }
                    $parents.Add($pdn)
                    Write-Log "Destination #$i : $pdn" -Level PASS
                    break
                }
            }
        }
        # Dynamic check: every destination must exist right now.
        foreach ($pd in $parents) {
            if (-not (Test-ADObjectExists -Dn $pd -Purpose 'destination container must exist')) { Invoke-Fatal "Destination does not exist: $pd" }
        }
        Write-Log "$($parents.Count) destination(s) confirmed." -Level PASS

        # ==================================================================================
        # STAGE 2: how many, what names, how many nested, what nested names
        # ==================================================================================
        Write-Stage -Number 2 -Text 'Naming the new OUs and their nested OUs' -Total $totalStages
        Write-Section 'NAME THE NEW OUs AND THEIR NESTED OUs (no changes are made)'
        $index = 0
        foreach ($pd in $parents) {
            Write-Host ''
            Write-Host "  Destination: $pd" -ForegroundColor Cyan
            $newCount = Read-Count -Prompt "How many NEW OUs do you want to create in $pd ?" -Min 1 -Max 50
            $takenTop = New-Object System.Collections.Generic.List[string]
            for ($n = 1; $n -le $newCount; $n++) {
                # Top-level name for this destination: valid, unique in this plan, not existing in AD, similar-name warning.
                $topName = Read-NewOUName -Prompt "Name of new OU $n of $newCount (in $pd)" -ParentDn $pd -Taken $takenTop.ToArray() -CheckSimilar
                $takenTop.Add($topName)
                $topDn = "OU=$topName,$pd"
                $index++
                $topItem = [pscustomobject]@{
                    Index = $index; Depth = 0; SourceName = ''; SourceDn = '(new OU - not a copy)'; SourceParentDn = ''
                    NewName = $topName; NewParentDn = $pd; NewDn = $topDn; Status = 'Pending'; Detail = ''; Guid = ''
                }
                $script:Plan.Add($topItem)
                # Nested OUs directly under this new OU (one level).
                $nestedCount = Read-Count -Prompt "How many NESTED OUs do you want inside '$topName'? (0 = none)" -Min 0 -Max 50
                $takenNested = New-Object System.Collections.Generic.List[string]
                for ($k = 1; $k -le $nestedCount; $k++) {
                    # The parent '$topDn' does not exist yet, so the 'already exists in AD' check inside simply finds nothing; the
                    # create step re-checks right before creating.
                    $nName = Read-NewOUName -Prompt "Name of nested OU $k of $nestedCount (inside '$topName')" -ParentDn $topDn -Taken $takenNested.ToArray()
                    $takenNested.Add($nName)
                    $index++
                    $script:Plan.Add([pscustomobject]@{
                            Index = $index; Depth = 1; SourceName = ''; SourceDn = '(new OU - not a copy)'; SourceParentDn = ''
                            NewName = $nName; NewParentDn = $topDn; NewDn = "OU=$nName,$topDn"; Status = 'Pending'; Detail = ''; Guid = ''
                        })
                }
            }
        }
        $total = $script:Plan.Count
        # Protection from accidental deletion (the ADUC default is ON).
        $protect = $true
        $pa = Read-Host 'Protect the new OUs from accidental deletion? (Enter = yes, type N for no)'
        Write-Log "Operator answered: protect from accidental deletion  =>  '$pa'" -Level INPUT
        if ($pa.Trim() -ieq 'N') { $protect = $false }
        Write-Log "Plan built: $total new OU(s). Protect from accidental deletion: $protect." -Level PASS

        # ==================================================================================
        # STAGE 3: review + YES
        # ==================================================================================
        Write-Stage -Number 3 -Text 'Reviewing the plan and waiting for your confirmation' -Total $totalStages
        Write-Section 'REVIEW THE PLAN AND CONFIRM'
        Write-LogRaw "Domain controller : $($adp['Server'])"
        Write-LogRaw "Operation         : create $total NEW OU(s) (empty containers, not copies)"
        Write-LogRaw "Protected         : $(if ($protect) { 'yes (protected from accidental deletion)' } else { 'no' })"
        Write-LogRaw 'Permissions       : new OUs get the normal inherited permissions of their parent'
        Write-LogRaw ''
        $lastParent = $null
        foreach ($p in $script:Plan) {
            # Show each destination once, then the new OUs indented under it.
            if ($p.Depth -eq 0 -and $p.NewParentDn -ne $lastParent) { Write-LogRaw "In $($p.NewParentDn):" 'Cyan'; $lastParent = $p.NewParentDn }
            Write-LogRaw (("    {0}{1}" -f ('    ' * $p.Depth), $p.NewName)) 'White'
        }
        Write-LogRaw ''
        if ($WhatIfPreference) { Write-Log 'WhatIf mode: no confirmation needed and nothing will be created.' -Level WHATIF }
        else {
            $answer = Read-Host "Type YES (all caps) to create these $total OU(s), anything else cancels"
            Write-Log "Operator typed: '$answer'" -Level INPUT
            if ($answer -cne 'YES') {
                Write-Log 'Cancelled by operator. No changes were made.' -Level WARN
                foreach ($p in $script:Plan) { $p.Status = 'Cancelled' }
                $outcome = 'CANCELLED BY OPERATOR (nothing created)'
                $script:LastRunOk = $true
                return
            }
        }

        # Manifest for undo (same format as a copy run; SourceDn says these are not copies).
        $runStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $script:ManifestInfo = @{
            RunStamp = $runStamp; Operator = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            Computer = $env:COMPUTERNAME; Server = [string]$adp['Server']; SourceDn = '(new OUs - not a copy)'; NewRootDn = ($parents.ToArray() -join '; ')
        }
        if (-not $WhatIfPreference) {
            $script:ManifestFile = Join-Path $script:LogDir ("{0}_{1}_Manifest.json" -f $script:ScriptName, $runStamp)
            Write-Log "Undo manifest for this run: $($script:ManifestFile)" -Level INFO
        }

        # ==================================================================================
        # STAGE 4: create (parents first; plan order already guarantees it). First failure stops the run.
        # ==================================================================================
        Write-Stage -Number 4 -Text 'Creating the OUs (parents first)' -Total $totalStages
        Write-Section 'CREATE THE NEW OUs (parents first; the first failure stops the run)'
        $done = 0
        $failed = $false
        foreach ($p in $script:Plan) {
            $done++
            Write-Progress -Activity 'Creating new OUs' -Status "($done of $total) $($p.NewDn)" -PercentComplete ([int](($done - 1) / $total * 100))
            Write-Log "[$done/$total] Creating $($p.NewDn)   (new OU)" -Level STEP
            if ($failed) { $p.Status = 'Skipped'; $p.Detail = 'Skipped because an earlier OU failed'; continue }
            $attempted = $false
            $createdOk = $false
            try {
                # Dynamic re-checks right before the change. A nested OU's parent only exists in a -WhatIf simulation.
                if (-not (Test-ADObjectExists -Dn $p.NewParentDn -Purpose 'parent must exist right now')) {
                    if ($WhatIfPreference -and $p.Depth -gt 0) { <# parent only exists in the simulation #> }
                    else { Invoke-Fatal "Parent container no longer exists: $($p.NewParentDn)" }
                }
                if (Test-ADObjectExists -Dn $p.NewDn -Purpose 'new OU must NOT exist yet') { Invoke-Fatal "$($p.NewDn) already exists (created by someone/something else since the pre-check)." }
                if (-not $PSCmdlet.ShouldProcess($p.NewDn, 'Create organizational unit')) {
                    $p.Status = 'WhatIf'
                    Write-Log "Would create $($p.NewDn)" -Level WHATIF
                    continue
                }
                # Plain variables for the script block (it reads them from this scope).
                $newName = $p.NewName; $newParent = $p.NewParentDn
                $attempted = $true
                $newOu = Invoke-ADCommand `
                    -Display ("New-ADOrganizationalUnit -Name {0} -Path {1} -ProtectedFromAccidentalDeletion `${2} -PassThru{3}" -f (Format-Quoted $newName), (Format-Quoted $newParent), $protect.ToString().ToLower(), (Get-ServerText)) `
                    -Action { New-ADOrganizationalUnit -Name $newName -Path $newParent -ProtectedFromAccidentalDeletion $protect -PassThru @adp -ErrorAction Stop } `
                    -Describe { param($x) "created $($x.DistinguishedName)  ObjectGUID $($x.ObjectGUID)" }
                $createdOk = $true
                $guidText = [string]$newOu.ObjectGUID
                $script:Created.Add([pscustomobject]@{
                        Index = $p.Index; SourceDn = $p.SourceDn; NewDn = $p.NewDn; ObjectGuid = $guidText
                        CreatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); Note = ''; UndoStatus = ''; UndoAt = ''
                    })
                $p.Status = 'Created'
                $p.Guid = $guidText
                # Manifest written NOW so a crash after this point still leaves an undo record.
                Save-Manifest
                Write-Log "Created $($p.NewDn)  (recorded in the undo manifest)" -Level OK
            }
            catch {
                $failed = $true
                $p.Status = 'Failed'
                $p.Detail = $_.Exception.Message
                Write-Log "Failed at $($p.NewDn): $($_.Exception.Message)" -Level ERROR
                Write-Log 'Stopping. The remaining OUs will NOT be created and nothing will be forced.' -Level ERROR
                # The create command may have succeeded on the DC even though it reported an error: check and record it.
                if ($attempted -and -not $createdOk) {
                    try {
                        $ghost = Invoke-ADCommand -Display "Get-ADObject -Identity $(Format-Quoted $p.NewDn)$(Get-ServerText)    # did the failed create actually succeed?" `
                            -Action { Get-ADObject -Identity $p.NewDn @adp -ErrorAction Stop } -NotFoundIsOk `
                            -Describe { param($x) "EXISTS, ObjectGUID $($x.ObjectGUID)" }
                        if ($ghost) {
                            $script:Created.Add([pscustomobject]@{
                                    Index = $p.Index; SourceDn = $p.SourceDn; NewDn = $p.NewDn; ObjectGuid = [string]$ghost.ObjectGUID
                                    CreatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); Note = 'Create command reported an error but the OU exists; recorded so it can be undone'; UndoStatus = ''; UndoAt = ''
                                })
                            $p.Guid = [string]$ghost.ObjectGUID
                            $p.Detail += '  (the OU does exist on the DC and was added to the undo manifest)'
                            Save-Manifest
                        }
                    }
                    catch { Write-Log "Could not confirm whether $($p.NewDn) exists: $($_.Exception.Message)" -Level WARN }
                }
            }
        }
        Write-Progress -Activity 'Creating new OUs' -Completed
        if ($failed) { Invoke-Fatal 'Creation stopped early because of the error above. See the run summary for what was and was not created.' }

        # ==================================================================================
        # STAGE 5: verify
        # ==================================================================================
        if (-not $WhatIfPreference) {
            Write-Stage -Number 5 -Text 'Verifying that every new OU exists' -Total $totalStages
            Write-Section 'VERIFY THAT EVERY NEW OU EXISTS'
            $verified = 0
            foreach ($e in $script:Created) {
                if (Test-ADObjectExists -Dn $e.NewDn -Purpose 'verify after create') { $verified++ }
                else { Write-Log "Verification failed: $($e.NewDn) was reported created but cannot be found." -Level ERROR }
            }
            if ($verified -ne $total) { Invoke-Fatal "Verification mismatch: expected $total OUs, found $verified." }
            Write-Log "Verified $verified of $total new OU(s) exist on $($adp['Server'])." -Level PASS
            $outcome = 'SUCCESS'
        }
        else { $outcome = 'WHAT-IF (nothing was created)' }
        $script:LastRunOk = $true
    }
    catch {
        Write-Progress -Activity 'Creating new OUs' -Completed
        $msg = $_.Exception.Message
        if ($msg -like 'FATAL:*') { Write-Log $msg -Level FATAL }
        else {
            Write-Log "Unexpected error: $msg" -Level FATAL
            Write-Log "At: $($_.ScriptStackTrace)" -Level ERROR
        }
        # Same failure handling as the copy: list what was created and offer Undo.
        if ($script:Created -and $script:Created.Count -gt 0 -and -not $WhatIfPreference) {
            $createdCount = $script:Created.Count
            Write-Section 'FAILURE HANDLING - OFFER TO UNDO'
            Write-Log "$createdCount OU(s) were created before the stop:" -Level WARN
            foreach ($c in $script:Created) { Write-LogRaw "   $($c.NewDn)" 'Yellow' }
            if ($script:ManifestFile) { Write-Log "Undo manifest: $($script:ManifestFile)" -Level INFO }
            $doUndo = $false
            if ($WithRollback) { $doUndo = $true; Write-Log '-RollbackOnFailure was set: undoing automatically.' -Level INFO }
            elseif ($Interactive) {
                $ans = Read-Host "Type UNDO to remove the $createdCount OU(s) that were just created, or press Enter to keep them for review"
                Write-Log "Operator typed: '$ans'" -Level INPUT
                if ($ans -ceq 'UNDO') { $doUndo = $true }
            }
            if ($doUndo) {
                try { Invoke-OUUndo -Items $script:Created.ToArray() -Reason 'The create run failed part-way' -Interactive $false -AlreadyConfirmed $true -WhatIf:$false }
                catch { Write-Log "The undo itself failed: $($_.Exception.Message)" -Level FATAL }
                foreach ($e in $script:Created) {
                    $pp = @($script:Plan | Where-Object { $_.NewDn -eq $e.NewDn })
                    if ($pp.Count -gt 0 -and $e.UndoStatus) { $pp[0].Status = "RolledBack ($($e.UndoStatus))" }
                }
                $outcome = 'FAILED - created OUs were rolled back (see undo summary)'
            }
            else {
                Write-Log 'The OUs were LEFT IN PLACE. Review them in ADUC, or choose Undo from the menu and pick the manifest above.' -Level WARN
                $outcome = 'FAILED - created OUs were left in place (undo available)'
            }
        }
        else { Write-Log 'No changes were made to AD.' -Level INFO; $outcome = 'FAILED - no changes were made' }
        $script:LastRunOk = $false
    }
    finally {
        Write-Progress -Id 2 -Activity 'Copy OU structure - overall progress' -Completed
        # Summary + results CSV (even for failures/cancellations) so there is always a record.
        if ($script:Plan -and $script:Plan.Count -gt 0) { Write-RunSummary -Outcome $outcome }
        if ($script:Plan -and $script:Plan.Count -gt 0 -and $script:CsvFile) {
            try {
                $script:Plan | Select-Object Index, SourceDn, NewDn, Status, Guid, Detail |
                    Export-Csv -Path $script:CsvFile -NoTypeInformation -Append -Encoding UTF8 -WhatIf:$false -ErrorAction Stop
                Write-Log "Results CSV     : $($script:CsvFile)" -Level INFO
            }
            catch { Write-Log "Could not write results CSV: $($_.Exception.Message)" -Level WARN }
        }
    }
}

function Show-MainMenu {
    <#
        Interactive main menu. Returns '1' (copy), '2' (undo), '3' (exit), 'N' (create new OUs) or 'T' (self-test). Only used when the script is started without
        -SourceOU / -Undo / -NoPrompt.
    #>
    Write-Host ''
    Write-Host '  MAIN MENU' -ForegroundColor Cyan
    Write-Host '  [1] Copy an OU structure (with its nested OUs)'
    Write-Host '  [N] Create NEW OUs from scratch (top level or inside existing OUs, with nested OUs)'
    Write-Host '  [2] Undo a previous copy or create (uses the saved manifest)'
    Write-Host '  [T] Self-test (creates temporary test OUs, copies them, verifies permissions, removes them)'
    Write-Host '  [3] Exit and clean up'
    while ($true) {
        # Keep asking until the answer is exactly 1, 2 or 3 (every answer is logged as INPUT).
        $c = Read-Host 'Choose 1, 2, 3, N or T'
        Write-Log "Operator input: main menu choice = '$c'" -Level INPUT
        if ($c.Trim() -in @('1', '2', '3', 'N', 'T')) { return $c.Trim().ToUpper() }
        Write-Log 'Please enter 1, 2, 3, N or T.' -Level WARN
    }
}

# ----------------------------------------------------------------------------------------------
# ENTRY POINT
# ----------------------------------------------------------------------------------------------
$exitCode = 0
# Capture the parameters the script was started with. Initialize-Logging writes them to the log header (inside a
# function, $PSBoundParameters would be that function's own).
$script:BoundParams = $PSBoundParameters
try {
    # Where to save the logs: asked only in an interactive run when -OutputPath was not given. This happens BEFORE the log exists,
    # so the answer is written to the log right after Initialize-Logging.
    $outputAnswer = $null
    if (-not $PSBoundParameters.ContainsKey('OutputPath') -and -not $NoPrompt.IsPresent) {
        while ($true) {
            $outputAnswer = Read-Host 'Where should logs and results be saved? (Enter = C:\temp)'
            if ([string]::IsNullOrWhiteSpace($outputAnswer)) { $outputAnswer = 'C:\temp'; break }
            $outputAnswer = $outputAnswer.Trim().Trim('"')
            # Must be a full path (drive letter or UNC share), not a relative one, so the location is unambiguous.
            if ([System.IO.Path]::IsPathRooted($outputAnswer) -and (Test-Path -LiteralPath $outputAnswer -IsValid)) { break }
            Write-Host "  '$outputAnswer' is not a valid full path (example: D:\Logs or \\server\share\logs). Try again." -ForegroundColor Yellow
        }
        $script:OutputBase = $outputAnswer
        $script:LogRoot    = Join-Path $script:OutputBase $script:ScriptName
        $script:LogDir     = Join-Path $script:LogRoot (Get-Date -Format 'yyyy-MM-dd')
    }
    Initialize-Logging
    if ($null -ne $outputAnswer) { Write-Log "Operator answered: output location  =>  '$outputAnswer'" -Level INPUT }
    Write-Log "Output location: $($script:OutputBase)  (log folder: $($script:LogDir))" -Level INFO
    Write-Host ''
    Write-Host '=======================================================' -ForegroundColor Cyan
    Write-Host "  Copy-OUStructure  |  v$($script:ScriptVer)" -ForegroundColor Cyan
    Write-Host "  Log folder: $($script:LogDir)" -ForegroundColor Cyan
    Write-Host '=======================================================' -ForegroundColor Cyan
    Write-Log "Script started by $([Security.Principal.WindowsIdentity]::GetCurrent().Name) on $env:COMPUTERNAME" -Level INFO

    # Environment checks: OS, PowerShell, AD module, domain controller. A failure throws and lands in the catch block
    # below; no AD changes have been made at this point.
    Test-Environment

    # $interactive is $false only for -NoPrompt (unattended) runs.
    $interactive = -not $NoPrompt.IsPresent
    $srcArg = $SourceOU; $nameArg = $NewOUName; $parentArg = $TargetParentDN; $nestedArg = $NestedOUNames

    # Choose what to do: (1) -Undo on the command line, (2) a copy driven entirely by parameters, (3) the interactive
    # menu.
    if ($SelfTest) {
        # Self-test from the command line (creates and removes temporary test OUs)
        Invoke-SelfTest -ParentDN $TestParentDN -Interactive $interactive
        if (-not $script:LastRunOk) { $exitCode = 1 }
    }
    elseif ($Undo) {
        # Direct undo from the command line
        Start-UndoFromManifest -Path $ManifestPath -Interactive $interactive -WhatIf:$WhatIfPreference
        if (-not $script:LastRunOk) { $exitCode = 1 }
    }
    elseif ($PSBoundParameters.ContainsKey('SourceOU') -or $NoPrompt) {
        # Direct copy from the command line (single run)
        Invoke-OUCopy -SourceName $srcArg -NewRootName $nameArg -ParentDN $parentArg -NestedMap $nestedArg `
            -Interactive $interactive -WithGPLinks (-not $SkipGPLinks.IsPresent) -WithPermissions (-not $SkipPermissions.IsPresent) -WithRollback $RollbackOnFailure.IsPresent -WhatIf:$WhatIfPreference
        if (-not $script:LastRunOk) { $exitCode = 1 }
    }
    else {
        # Interactive menu: every action returns to the menu when it finishes
        while ($true) {
            # Menu loop: each action finishes and returns here; only option 3 leaves the loop.
            $choice = Show-MainMenu
            if ($choice -eq '3') { Write-Log 'Operator chose to exit.' -Level INFO; break }
            if ($choice -eq '1') {
                Invoke-OUCopy -SourceName $srcArg -NewRootName $nameArg -ParentDN $parentArg -NestedMap $nestedArg `
                    -Interactive $true -WithGPLinks (-not $SkipGPLinks.IsPresent) -WithPermissions (-not $SkipPermissions.IsPresent) -WithRollback $RollbackOnFailure.IsPresent -WhatIf:$WhatIfPreference
                # Command-line values are only used for the first copy in a menu session; later copies ask again.
                $srcArg = $null; $nameArg = $null; $parentArg = $null; $nestedArg = $null
            }
            elseif ($choice -eq 'N') {
                Invoke-OUCreateNew -Interactive $true -WithRollback $RollbackOnFailure.IsPresent -WhatIf:$WhatIfPreference
            }
            elseif ($choice -eq 'T') {
                Invoke-SelfTest -ParentDN $TestParentDN -Interactive $true
            }
            else {
                Start-UndoFromManifest -Path $ManifestPath -Interactive $true -WhatIf:$WhatIfPreference
                $ManifestPath = $null
            }
            if (-not $script:LastRunOk) { $exitCode = 1 }
        }
    }
}
catch {
    # Anything that escapes (environment checks, logging setup) lands here.
    $msg = $_.Exception.Message
    if ($script:LogFile) { Write-Log $msg -Level FATAL }
    else { Write-Host $msg -ForegroundColor White -BackgroundColor Red }
    Write-Host 'No changes were made to AD.' -ForegroundColor Yellow
    $exitCode = 1
}
finally {
    # ------------------------------------------------------------------------------------------
    # CLEANUP: runs on success, failure and Ctrl+C.
    # No Graph/Entra session is used by this script; this clears the AD credential, session state,
    # script variables and the AD module so nothing lingers in the PowerShell session.
    # ------------------------------------------------------------------------------------------
    if ($script:LogFile) {
        Write-LogRaw ''
        Write-Log 'Cleaning up session (credential, variables, AD module).' -Level INFO
    }
    Write-Progress -Activity 'Copying OU structure' -Completed
    # Drop the credential object from memory.
    $Credential = $null
    $script:AdParams = $null
    # Unload the AD module so nothing lingers in the PowerShell session.
    Get-Module -Name ActiveDirectory -ErrorAction SilentlyContinue | Remove-Module -Force -WhatIf:$false -ErrorAction SilentlyContinue
    if ($script:LogFile) {
        Write-LogRaw ('#' * 100) -FileOnly
        Write-LogRaw "# END OF LOG  -  exit code $exitCode  -  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -FileOnly
        Write-LogRaw ('#' * 100) -FileOnly
        Write-Host ''
        Write-Host "Log file: $($script:LogFile)" -ForegroundColor Cyan
    }
    # Clear the script-scope variables this script created so no stale state is left for a later run in the same window.
    Remove-Variable -Name OutputBase, Created, Plan, AdParams, LastRunOk, ManifestFile, ManifestInfo, OpCounter, BoundParams, DomainDn -Scope Script -Force -WhatIf:$false -ErrorAction SilentlyContinue
    Remove-Variable -Name srcArg, nameArg, parentArg, nestedArg, interactive, choice -Scope Script -Force -WhatIf:$false -ErrorAction SilentlyContinue
    # Ask .NET to release anything that is no longer referenced.
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()
}

# Exit code for callers: 0 = everything OK, 1 = something failed or was not created/removed. 'return' (not 'exit') is
# used so a console or ISE window is not closed.
$global:LASTEXITCODE = $exitCode
return
