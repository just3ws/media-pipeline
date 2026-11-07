import Darwin
import Foundation

struct CopyFailure: Error, CustomStringConvertible {
    let description: String
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(EXIT_FAILURE)
}

let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    fail("usage: media_pipeline_coordinated_copy.swift SOURCE DESTINATION EXPECTED_BYTES")
}

let sourceURL = URL(fileURLWithPath: arguments[1]).standardizedFileURL.resolvingSymlinksInPath()
let destinationURL = URL(fileURLWithPath: arguments[2]).standardizedFileURL
guard let expectedBytes = Int64(arguments[3]), expectedBytes > 0 else {
    fail("expected byte count must be a positive integer")
}

let partialURL = destinationURL.deletingLastPathComponent()
    .appendingPathComponent(".\(destinationURL.lastPathComponent).\(UUID().uuidString).partial")
let coordinator = NSFileCoordinator(filePresenter: nil)
var coordinationError: NSError?
var copyError: Error?
var copiedBytes: Int64 = 0

let copySource: (URL) -> Void = { coordinatedURL in
    do {
        let values = try coordinatedURL.resourceValues(forKeys: [.fileSizeKey])
        guard let sourceBytes = values.fileSize, Int64(sourceBytes) == expectedBytes else {
            throw CopyFailure(description: "coordinated source size does not match expected bytes")
        }

        _ = FileManager.default.createFile(atPath: partialURL.path, contents: nil)
        let input = try FileHandle(forReadingFrom: coordinatedURL)
        let output = try FileHandle(forWritingTo: partialURL)
        defer {
            try? input.close()
            try? output.close()
        }

        var nextProgress = max(expectedBytes / 10, 1)
        while true {
            let chunk = try input.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }

            try output.write(contentsOf: chunk)
            copiedBytes += Int64(chunk.count)
            if copiedBytes >= nextProgress {
                print("progress\t\(copiedBytes)\t\(expectedBytes)")
                fflush(stdout)
                nextProgress += max(expectedBytes / 10, 1)
            }
        }
        try output.synchronize()

        guard copiedBytes == expectedBytes else {
            throw CopyFailure(description: "coordinated copy ended at \(copiedBytes) of \(expectedBytes) bytes")
        }
        guard Darwin.rename(partialURL.path, destinationURL.path) == 0 else {
            throw CopyFailure(description: "could not atomically install staged copy: \(String(cString: strerror(errno)))")
        }
        print("complete\t\(copiedBytes)")
        fflush(stdout)
    } catch {
        copyError = error
    }
}

if sourceURL.pathComponents.contains("CloudStorage") {
    coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinationError, byAccessor: copySource)
} else {
    // Ordinary local files have no File Provider presenter to coordinate with.
    copySource(sourceURL)
}

if let coordinationError {
    try? FileManager.default.removeItem(at: partialURL)
    fail("coordinated read failed: \(coordinationError.localizedDescription)")
}
if let copyError {
    try? FileManager.default.removeItem(at: partialURL)
    fail("coordinated copy failed: \(copyError.localizedDescription)")
}
