import Foundation

enum GitError: LocalizedError {
    case engineNotLinked
    case repositoryNotFound(String)
    case operationFailed(code: Int32, message: String)

    var errorDescription: String? {
        switch self {
        case .engineNotLinked:
            return "libgit2.xcframework is not linked yet."
        case .repositoryNotFound(let path):
            return "Repository not found: \(path)"
        case .operationFailed(let code, let message):
            return "Git error (\(code)): \(message)"
        }
    }
}
