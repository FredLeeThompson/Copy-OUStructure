# Changelog

All notable changes to Copy-OUStructure.ps1 are listed here, newest first.

## 1.5.0
- New `-OutputPath` parameter, plus a startup question in interactive runs, to save logs, results and manifests under a folder of your choice. The script still creates its own dated `Run_` folders there.

## 1.4.2
- The undo manifest list now shows the names of the OUs each manifest created, indented by depth.

## 1.4.1
- Every run writes to its own subfolder: `<OutputPath>\Copy-OUStructure\<yyyy-MM-dd>\Run_<yyyyMMdd_HHmmss>\`.

## 1.4.0
- New menu option N: create brand-new OUs (at the domain top level or inside one or several existing OUs) with nested OUs under each.

## 1.3.1
- Fixed a self-test crash (`@()` over generic lists).
- RESULT counts of 0 were logged as 1.

## 1.3.0
- Self-test mode (`-SelfTest` or menu option T): temporary test OUs, a real copy, check-by-check verification and clean-up.

## 1.2.0
- Also copies delegated permissions (explicit ACEs and block inheritance), more OU attributes, and GPO links by default (`-SkipGPLinks` and `-SkipPermissions` to opt out).

## 1.1.2
- OU prompt: type `*` to browse every OU in the domain in pages and pick one by number.

## 1.1.1
- The domain controller is chosen from a scanned list (automatic if only one is usable, otherwise you pick).

## 1.1.0
- Added the manifest and Undo (automatic offer on failure, standalone from the menu or with `-Undo`).
- Sectioned, audit-style log listing every command and result.
- Main menu that returns to the menu after each action.

## 1.0.0
- Initial version.
