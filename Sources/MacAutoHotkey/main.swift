import Foundation

// Unbuffer stdout: CLI output goes to pipes/logs when run from agents or
// redirection, and block-buffered output would be lost on Ctrl+C (and is
// invisible to live log readers like `--debug-keys`).
setvbuf(stdout, nil, _IONBF, 0)

if MacAHKApplication.shouldRun(arguments: CommandLine.arguments) {
    MacAHKApplication.run()
} else {
    let cli = CommandLineInterface()
    do {
        try cli.run(arguments: CommandLine.arguments)
    } catch let error as AHKError {
        fputs("macahk: \(error.message)\n", stderr)
        exit(1)
    } catch {
        fputs("macahk: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}
