import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
if !arguments.isEmpty, !arguments[0].hasPrefix("-psn") {
    exit(CommandLineInterface.run(arguments))
}

MainActor.assumeIsolated {
    SetupApp.run()
}
