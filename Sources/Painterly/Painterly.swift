import Foundation

@main
struct Painterly {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        do {
            switch arguments.first {
            case nil:
                let dusk = try Scene.named("Dusk")
                let app = App(wallpaper: try Wallpaper(scene: dusk, turnedOff: Settings.turnedOff(in: dusk)))
                // NSApplication doesn't keep its delegate alive, so hold on to it here.
                withExtendedLifetime(app) { app.run() }
            case "snapshot":
                let command = try SnapshotCommand(arguments: Array(arguments.dropFirst()))
                try command.snapshot.write(to: command.output)
                print("Saved \(command.output.path)")
            case "--help":
                print(usage)
            case let unknown?:
                throw Failure("Unknown command \(unknown).\n\n\(usage)")
            }
        } catch {
            exit(reporting: error)
        }
    }
}

func exit(reporting error: any Error) -> Never {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
}
