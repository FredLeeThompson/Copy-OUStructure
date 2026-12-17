# Accessibility

## Our commitment

Copy-OUStructure is a command-line tool. I want it to be usable by as many administrators as possible, including people who use screen readers, magnifiers or high-contrast settings.

## Supported environments

- Windows PowerShell 5.1 and PowerShell 7 on Windows
- The standard Windows console, Windows Terminal and the PowerShell ISE or VS Code terminal

## How the tool is designed

- It is text only, with no graphical interface and no mouse needed.
- Every status is written as words as well as colour: the log and screen use labels such as `[PASS]`, `[WARN]`, `[ERROR]` and `[FATAL]`, so nothing depends on colour alone.
- Every question and result is plain text and appears in the order it happens.
- All output is also saved to a plain-text log file that can be read with any tool.
- Help is available in the standard PowerShell way: `Get-Help .\Copy-OUStructure.ps1 -Full`

## Known limitations

- The script has not been formally tested with screen readers.
- The interactive menu uses typed answers only, which some users may find slow. Most tasks can be done with parameters instead, so the menu is not required.
- The startup banner and menu use line characters and spacing that screen readers may read out loud.
- Long log lines can wrap in narrow windows.

## Reporting a barrier

If you find something hard to use, please [open an issue](https://github.com/FredLeeThompson/Copy-OUStructure/issues/new/choose) and describe what you were trying to do, the tools you use and what got in the way. I will do my best to fix it.
