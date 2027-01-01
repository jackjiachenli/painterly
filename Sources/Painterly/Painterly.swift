import Foundation

@main
struct Painterly {
    static func main() {
        let arguments = CommandLine.arguments.dropFirst()
        guard arguments.first == "snapshot" else {
            print(usage)
            return
        }
        do {
            let command = try SnapshotCommand(arguments: Array(arguments.dropFirst()))
            try command.snapshot.write(to: command.output)
            print("Saved \(command.output.path)")
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
