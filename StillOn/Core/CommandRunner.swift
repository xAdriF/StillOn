import Foundation

/// Runs short-lived system commands without blocking the caller.
///
/// Only fixed executables and fixed argument lists are ever executed; no user
/// input is interpolated into a shell.
enum CommandRunner {
    struct Result: Sendable {
        let status: Int32
        let stdout: String
        let stderr: String

        var succeeded: Bool { status == 0 }
        var combined: String {
            [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }

    static func run(_ executable: String,
                    _ arguments: [String],
                    timeout: TimeInterval = 15,
                    standardInput: Data? = nil) async -> Result {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            let inPipe = Pipe()
            if standardInput != nil { process.standardInput = inPipe }

            var didResume = false
            let lock = NSLock()

            func finish(_ result: Result) {
                lock.lock()
                defer { lock.unlock() }
                guard !didResume else { return }
                didResume = true
                continuation.resume(returning: result)
            }

            // Read both pipes concurrently to avoid pipe-buffer deadlocks.
            let group = DispatchGroup()
            let outputLock = NSLock()
            var outData = Data()
            var errData = Data()

            group.enter()
            DispatchQueue.global(qos: .utility).async {
                outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }

            process.terminationHandler = { finished in
                group.wait()
                outputLock.lock()
                let out = String(data: outData, encoding: .utf8) ?? ""
                let err = String(data: errData, encoding: .utf8) ?? ""
                outputLock.unlock()
                finish(Result(status: finished.terminationStatus, stdout: out, stderr: err))
            }

            do {
                try process.run()
                if let standardInput {
                    inPipe.fileHandleForWriting.write(standardInput)
                    try? inPipe.fileHandleForWriting.close()
                }
            } catch {
                finish(Result(status: -1, stdout: "", stderr: error.localizedDescription))
                return
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if process.isRunning {
                    process.terminate()
                    DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                    }
                }
            }
        }
    }
}
