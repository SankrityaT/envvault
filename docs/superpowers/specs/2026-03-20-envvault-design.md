# EnvVault Design Spec

## Overview

EnvVault is a macOS tool for managing `.env` files across development projects. It acts as a **vault** — the source of truth for environment variables — so you never lose keys when deleting repos, and can restore them instantly after a fresh `git clone`.

Ships as both a **CLI** (`envvault`) and a **SwiftUI macOS app** with clean, aesthetic UI.

## Architecture

Three Swift Package Manager targets, no Xcode project:

| Target | Type | Dependencies |
|---|---|---|
| `EnvVaultCore` | Library | Foundation, Security (Keychain), LocalAuthentication (Touch ID) |
| `envvault` | Executable | EnvVaultCore, swift-argument-parser |
| `EnvVaultApp` | Executable | EnvVaultCore, SwiftUI |

Data flow: **CLI/GUI → EnvVaultCore → Keychain + Filesystem**

## Core Components

### 1. Models

- **`VaultProject`** — id (UUID), name, folderPath, lastSynced, trackedFiles (list of env file names like `.env`, `.env.local`)
- **`VaultEntry`** — id (UUID), projectId, key, value (in-memory only, not persisted to index), sourceFile, createdAt, updatedAt
- **`VaultConfig`** — version (Int, starts at 1), scanRoots ([String]), vaultPath

The `vault.json` index stores project metadata and entry keys/sourceFiles but **never** secret values. Values live exclusively in Keychain. The index includes a top-level `version` field for future schema migrations.

### 2. Env File Parser

Parses `.env` files following standard conventions:
- `KEY=value` pairs
- `#` comments (full-line and inline)
- Quoted values (single and double quotes)
- Multiline values: both backslash-continuation (`\` at end of line) and newlines inside double-quoted strings
- Blank lines ignored
- Export prefix ignored (`export KEY=value` treated as `KEY=value`)

### 3. Vault Storage

- **Vault index**: JSON file at `~/.envvault/vault.json` storing project metadata and entry keys (no secret values)
- **Secret values**: Stored in macOS Keychain as one item per project (a JSON blob of key-value pairs), keyed by project UUID. This avoids creating hundreds of individual Keychain items.
- On read: load index, pull project's value blob from Keychain, hydrate entries
- On write: update index, serialize project values to JSON, store in Keychain

### 4. Authentication

- **Primary**: Touch ID via LocalAuthentication framework
- **Fallback**: Master password (hashed with PBKDF2, stored in Keychain)
- Auth required on: app launch, CLI operations that read/write secrets, export
- **CLI session caching**: After successful auth, writes a timestamp to `~/.envvault/.session`. Subsequent CLI invocations within 5 minutes skip re-auth. The session file contains only a timestamp, no secrets.

### 5. Project Scanner

- Scans configured root directories (set via `envvault init` or settings) recursively
- Finds directories containing `.env*` files
- Ignores: `node_modules`, `.git`, `.build`, `vendor`, `venv`, `DerivedData`
- Can also manually register projects by path
- If a registered project's folder no longer exists on disk, it stays in the vault (data preserved) but is marked as "missing" in the UI/CLI

### 6. Search

- Search by key name across all projects
- Search by value (partial match)
- Filter by project, by env file variant
- Results show project name, file, key, and masked value

### 7. Export / Import

- **Export**: Encrypts vault data (index + values) into a single `.envvault-export` file using AES-256-GCM, protected by a user-provided password
- **Import**: Decrypts and merges into existing vault
  - CLI: `--on-conflict` flag with values `skip` (default), `overwrite`, or `rename`
  - GUI: Conflict resolution dialog showing diffs and letting user choose per-entry

### 8. Restore

- Writes vault entries back to `.env` files in a project directory
- Creates files that don't exist
- For existing files: updates matching keys, appends new keys. **Keys present in the file but not in the vault are preserved untouched.**
- Respects the original `sourceFile` mapping (`.env.local` entries go back to `.env.local`)
- Fails gracefully if target directory is read-only (error message, no partial writes)

### 9. Sync

Re-reads `.env` files from disk and updates the vault:
- New keys on disk → added to vault
- Changed values on disk → vault updated
- Keys in vault but missing from disk → kept in vault (never auto-delete)
- Updates `lastSynced` timestamp

## CLI Commands

```
envvault init                           # Set up vault, master password, configure scan roots
envvault add <path>                     # Register a project and import its .env files
envvault scan [<path>]                  # Auto-scan for projects (uses configured scan roots if no path given)
envvault list                           # List all projects in vault
envvault show <project>                 # Show entries for a project (values masked)
envvault show <project> --reveal        # Show actual values (requires auth)
envvault search <query>                 # Search keys/values across all projects
envvault sync [<project>]               # Re-read .env files from disk, update vault
envvault restore <project> [<path>]     # Write .env files back to disk
envvault remove <project>               # Remove project from vault
envvault export <file>                  # Export encrypted vault bundle
envvault import <file> [--on-conflict skip|overwrite|rename]  # Import vault bundle
```

## SwiftUI App

### Layout

- **Unlock screen**: Touch ID prompt on launch, with master password field as fallback
- **Sidebar**: Project list with search field, scan button, add button. Missing projects shown with warning icon.
- **Main area**: Selected project's entries grouped by source file (`.env`, `.env.local`, etc.)
- **Toolbar**: Search, restore, sync, settings

### Design

- System font (SF Pro) for UI, monospace (SF Mono) for keys and values
- Clean spacing, subtle separators
- Color-coded badges for env file variants
- Masked values by default, click to reveal
- Copy-to-clipboard on click for values
- Accent color theming

### Key Interactions

- Drag & drop a folder onto sidebar to add project
- Right-click project → Restore, Sync, Remove, Export
- Right-click entry → Copy Key, Copy Value, Edit, Delete
- Cmd+F for global search
- Cmd+C copies selected value

## File Structure

```
Sources/
  EnvVaultCore/
    Models.swift          # VaultProject, VaultEntry, VaultConfig
    EnvParser.swift       # .env file parser
    VaultStore.swift      # Vault storage (index + Keychain)
    KeychainManager.swift # Keychain CRUD wrapper
    AuthManager.swift     # Touch ID + master password
    ProjectScanner.swift  # Directory scanning
    SearchEngine.swift    # Cross-project search
    ExportManager.swift   # Export/import with encryption
    RestoreManager.swift  # Write entries back to .env files
  EnvVault/
    CLI.swift             # Main CLI entry point
    Commands/             # One file per CLI command
  EnvVaultApp/
    EnvVaultAppMain.swift # @main App entry
    Views/
      UnlockView.swift    # Touch ID / password unlock screen
      SidebarView.swift
      ProjectDetailView.swift
      EntryRowView.swift
      SearchView.swift
      SettingsView.swift
    ViewModels/
      AppViewModel.swift
      ProjectViewModel.swift
```

## Error Handling

- **Project folder missing**: Vault keeps the data, UI/CLI shows "missing" status. Restore prompts for a new path.
- **Keychain access denied**: Show clear error asking user to check System Settings > Privacy > Security.
- **Corrupt vault.json**: Attempt to load backup (`vault.json.bak`, written before each save). If no backup, show error with path to file.
- **Read-only restore target**: Fail with error message before writing anything (check permissions first).

## Non-Goals

- Cloud sync / iCloud
- Team sharing / multi-user
- Windows/Linux support
- Editing `.env` files in-place from the GUI (v1 is read + vault + restore)
