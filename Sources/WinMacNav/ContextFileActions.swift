import Foundation
import Darwin

enum ContextFileActions {
    enum Kind {
        case folder, text, markdown
        var suffix: String {
            switch self {
            case .folder: return ""
            case .text: return ".txt"
            case .markdown: return ".md"
            }
        }
        var stem: String { self == .folder ? "New Folder" : "New Document" }
    }

    // Never overwrite existing items, including symlinks.
    static func create(_ kind: Kind, in directory: URL, name requested: String? = nil) throws -> URL {
        guard directory.isFileURL else { throw CocoaError(.fileWriteUnsupportedScheme) }
        let stem = requested ?? kind.stem
        guard !stem.isEmpty, stem != ".", stem != "..", !stem.contains("/"), !stem.contains(":"), !stem.utf8.contains(0) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(fd) }
        for index in 1...1000 {
            let name = stem + (index == 1 ? "" : " (\(index))") + kind.suffix
            let result: Int32
            if kind == .folder {
                result = mkdirat(fd, name, 0o777)
            } else {
                let file = openat(fd, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o666)
                if file >= 0 { close(file); result = 0 } else { result = -1 }
            }
            if result == 0 { return directory.appendingPathComponent(name) }
            let error = errno
            if error != EEXIST { throw NSError(domain: NSPOSIXErrorDomain, code: Int(error)) }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
