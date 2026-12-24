import Foundation

enum FileChangeKind: String, Codable {
    case modified
    case added
    case deleted
    case untracked

    var badge: String {
        switch self {
        case .modified: return "M"
        case .added: return "A"
        case .deleted: return "D"
        case .untracked: return "U"
        }
    }
}

struct FileStatus: Identifiable, Hashable {
    var id: String { "\(isStaged ? "S" : "W"):\(path)" }
    let path: String
    let kind: FileChangeKind
    var isStaged: Bool
}

struct CommitNode: Identifiable, Hashable {
    let id: String
    let shortHash: String
    let message: String
    let author: String
    let date: Date
}

struct GitRepoInfo: Equatable {
    let isRepository: Bool
    let branch: String
    let remoteURL: String?
    var branches: [String] = []
}
