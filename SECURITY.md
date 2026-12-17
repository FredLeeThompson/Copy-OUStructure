# Security policy

## Supported versions

Only the latest release of Copy-OUStructure receives fixes. Please update to the newest version from the [Releases](https://github.com/FredLeeThompson/Copy-OUStructure/releases) page before reporting a problem.

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Use GitHub's private reporting instead:

1. Go to the [Security tab](https://github.com/FredLeeThompson/Copy-OUStructure/security) of this repository.
2. Click **Report a vulnerability**.
3. Describe the problem.

Please include:

- The script version (shown in the startup banner and in the changelog)
- Your PowerShell version (`$PSVersionTable.PSVersion`)
- What you did, what you expected, and what happened
- Why you believe it is a security problem

Remove real OU names, server names, domain names, account names and IP addresses from anything you send. Use placeholders such as `contoso.com`.

## What to expect

This is a personal open source project maintained in spare time. I will read every report and respond as soon as I can, but I can't promise a fixed response time.

## Scope

In scope: the script itself, for example a way it could delete or change objects it should not, write files outside its output folder, or leak information into its logs.

Out of scope: vulnerabilities in Active Directory, Windows, PowerShell or the ActiveDirectory module. Report those to Microsoft.

## Using the script safely

- Test in a lab and rehearse with `-WhatIf` before running against production.
- Treat the log, results and manifest files as sensitive. They can contain real OU names and server details.
- Run it with an account that has only the rights it needs.
