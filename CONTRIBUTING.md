# Contributing to Copy-OUStructure

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Before you start

- Read the [README](README.md) and the built-in help: `Get-Help .\Copy-OUStructure.ps1 -Full`
- Search the [existing issues](https://github.com/FredLeeThompson/Copy-OUStructure/issues) to see if it has already been reported
- Be kind. See the [Code of Conduct](CODE_OF_CONDUCT.md)

## Reporting a bug

Open an issue with the **Bug report** template and include:

- The script version and your PowerShell version
- What you ran (the command, or the menu options you chose)
- What you expected and what happened
- The relevant lines from the log, found by searching for `[ERROR]`, `[FATAL]` and `[WARN]`

**Remove real OU names, server names, domain names, account names and IP addresses** before you paste anything. Use placeholders such as `contoso.com`.

## Suggesting a feature

Open an issue with the **Feature request** template. Describe the problem you are trying to solve first, then the change you have in mind.

## Sending a pull request

1. Fork the repository and create a branch from `main` (for example `fix-undo-message`).
2. Make one focused change per pull request.
3. Test it (see below).
4. Update the changelog (`CHANGELOG.md`), the version in the script header, and the README or help if behaviour changed.
5. Open the pull request and fill in the template.

### Rules for changes to the script

- It must keep working on Windows PowerShell 5.1.
- Keep the safety rails: checks before changes, `-WhatIf`, the typed `YES` confirmation, logging of every command and result, the verify step, and an undo that only removes empty OUs listed in the manifest.
- Every Active Directory call goes through `Invoke-ADCommand` so it is logged.
- Never copy or move users, computers, groups or other leaf objects. The script only creates OUs.
- Add comments that explain why, not just what, and update the comment-based help for any new parameter, with an example.
- No real names, servers or credentials anywhere in the code, examples or documentation.

### Testing

I can't test every environment, so please tell me what you tested. At a minimum:

1. Run `.\Copy-OUStructure.ps1 -SelfTest` in a lab domain. It should pass every check and remove its test OUs.
2. Rehearse your change with `-WhatIf`.
3. If your change creates or removes OUs, run it for real in a lab and then use Undo.

## License

By contributing you agree that your contribution is licensed under the [MIT License](LICENSE).
