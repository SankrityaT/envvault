import ArgumentParser

@main
struct EnvVaultCLI: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "envvault",
        abstract: "Manage .env files across projects",
        version: "1.0.0",
        subcommands: [
            InitCommand.self,
            AddCommand.self,
            ScanCommand.self,
            ListCommand.self,
            ShowCommand.self,
            SearchCommand.self,
            SyncCommand.self,
            RestoreCommand.self,
            RemoveCommand.self,
            ExportCommand.self,
            ImportCommand.self,
        ]
    )
}
