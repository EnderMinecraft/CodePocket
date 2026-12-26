import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case vi
    case en

    var id: String { rawValue }

    var resolved: AppLanguage {
        switch self {
        case .vi, .en: return self
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("vi") ? .vi : .en
        }
    }

    func displayName(in current: AppLanguage) -> String {
        switch self {
        case .system: return current.resolved == .vi ? "Theo hệ thống" : "System Default"
        case .vi: return "Tiếng Việt"
        case .en: return "English"
        }
    }
}

enum L10nKey: CaseIterable {
    // Explorer & Navigation
    case explorerTitle, editorTitle, emptyNoFolder, emptyFolder, folderReadErrorTitle
    case openFile, openFolder, newFile, newFolder, newFilePlaceholder, newFolderPlaceholder
    case rename, renamePlaceholder, delete, deleteConfirmTitle, deleteConfirmMessage, copyItem, pasteItem, duplicateItem, copyPath, openAsWorkspace
    case create, cancel, save, done, ok, notice, emptyStateHint
    case recentWorkspaces, clearRecents

    // Unsaved changes & Tab/Split actions
    case unsavedTitle, unsavedMessage, saveAndClose, discardChanges
    case moveLeft, moveRight, closeOthers, closeAll, splitEditor, closeSplit

    // Find / Replace & Global Search
    case find, replace, replaceAll, findPlaceholder, replacePlaceholder, noMatches
    case globalSearchTitle, globalSearchPlaceholder, globalSearchEmpty, globalSearchNoResults, globalSearchCapReached
    case binaryFileNotice, imagePreviewReadOnly, largeFileNotice, openAnyway

    // Command Palette
    case commandPaletteTitle, commandPalettePlaceholder, commandsSection, filesSection

    // Settings
    case settingsTitle, sectionGeneral, language, forcePadLayout, showHiddenFiles, parentFolderHint
    case sectionEditor, theme, fontSize, lineNumbers, invisibleCharacters, quickActionBar, tabWidth, spacesForTab
    case sectionExtensions, soonBadge, extTerminal, extThemes
    case sectionAbout, version

    // Git / Source Control
    case sourceControlTitle, gitNotARepo, gitBranch, gitRemote, gitTokenSection, gitHostPlaceholder
    case gitTokenPlaceholder, gitSaveToken, gitTokenSaved, gitCommitSection, gitCommitMessagePlaceholder
    case gitCommit, gitChangesSection, gitNoChanges, gitDiffTitle, gitNoDiff, gitStagedSection, gitIdentitySection, gitAuthorNamePlaceholder, gitAuthorEmailPlaceholder, gitIdentityHint
    case gitRefresh, gitStage, gitStageAll, gitHistorySection, gitNoCommits, gitBranchesSection
    case gitCloneSection, gitCloneURLPlaceholder, gitCloneFolderPlaceholder, gitClone, gitInvalidURL
    case gitPush, gitFetch, gitPushDone, gitFetchDone

    // Terminal, SSH & SFTP (Stage 3)
    case terminalTitle, terminalLocal, terminalClear
    case sshTitle, sshSavedHosts, sshNewHost, sshNamePlaceholder, sshHostPlaceholder
    case sshPortPlaceholder, sshUsernamePlaceholder, sshPasswordPlaceholder
    case sshConnect, sshSaveAndConnect, sshDisconnect, sshConnecting, sshFailed
    case sshAuthMethod, sshAuthPassword, sshAuthKey, sshKeyHint
    case sshSecuritySection, sshResetKnownHosts, sshKnownHostsCleared, sshEditHost, sshUpdateAndConnect, sshKnownHostsEmpty, sshSftpLabel
    case sftpSaved, sftpBack

    // Errors
    case errReadFolder, errCreateFile, errCreateFolder, errRename, errDelete, errOpenFile, errSaveFailed
}

enum L10n {
    static func string(_ key: L10nKey, lang: AppLanguage) -> String {
        switch lang.resolved {
        case .vi: return vi(key)
        case .en, .system: return en(key)
        }
    }

    static func format(_ key: L10nKey, lang: AppLanguage, _ args: CVarArg...) -> String {
        String(format: string(key, lang: lang), arguments: args)
    }

    private static func vi(_ key: L10nKey) -> String {
        switch key {
        case .explorerTitle: return "Trình duyệt"
        case .editorTitle: return "Trình soạn thảo"
        case .emptyNoFolder: return "Chưa mở thư mục nào. Nhấn + góc trên để mở file hoặc thư mục."
        case .emptyFolder: return "Thư mục này đang trống. Nhấn + để tạo file mới."
        case .folderReadErrorTitle: return "Lỗi đọc thư mục"
        case .openFile: return "Mở file"
        case .openFolder: return "Mở thư mục"
        case .newFile: return "Tạo file mới"
        case .newFolder: return "Tạo thư mục mới"
        case .newFilePlaceholder: return "ví dụ: main.swift"
        case .newFolderPlaceholder: return "ví dụ: Sources"
        case .rename: return "Đổi tên"
        case .renamePlaceholder: return "Tên mới"
        case .copyItem: return "Sao chép"
        case .pasteItem: return "Dán"
        case .duplicateItem: return "Nhân bản"
        case .copyPath: return "Sao chép đường dẫn"
        case .openAsWorkspace: return "Mở làm workspace"
        case .delete: return "Xoá"
        case .deleteConfirmTitle: return "Xác nhận xoá"
        case .deleteConfirmMessage: return "Bạn có chắc muốn xoá \"%@\" không?"
        case .create: return "Tạo"
        case .cancel: return "Huỷ"
        case .save: return "Lưu"
        case .done: return "Xong"
        case .ok: return "OK"
        case .notice: return "Thông báo"
        case .emptyStateHint: return "Chọn file ở Trình duyệt hoặc nhấn + để mở file/thư mục."
        case .recentWorkspaces: return "Gần đây"
        case .clearRecents: return "Xoá lịch sử"

        case .unsavedTitle: return "Chưa lưu thay đổi"
        case .unsavedMessage: return "File \"%@\" có thay đổi chưa lưu. Bạn muốn làm gì?"
        case .saveAndClose: return "Lưu & Đóng"
        case .discardChanges: return "Bỏ thay đổi"
        case .moveLeft: return "Dịch trái"
        case .moveRight: return "Dịch phải"
        case .closeOthers: return "Đóng tab khác"
        case .closeAll: return "Đóng tất cả"
        case .splitEditor: return "Chia đôi editor"
        case .closeSplit: return "Đóng khung chia đôi"

        case .find: return "Tìm kiếm"
        case .replace: return "Thay thế"
        case .replaceAll: return "Tất cả"
        case .findPlaceholder: return "Tìm..."
        case .replacePlaceholder: return "Thay bằng..."
        case .noMatches: return "0"
        case .globalSearchTitle: return "Tìm trong workspace"
        case .globalSearchPlaceholder: return "Tìm chuỗi trong tất cả file..."
        case .globalSearchEmpty: return "Nhập từ khoá để tìm trên toàn bộ thư mục."
        case .globalSearchNoResults: return "Không tìm thấy kết quả nào."
        case .globalSearchCapReached: return "Đang hiển thị 200 kết quả đầu tiên."
        case .binaryFileNotice: return "File nhị phân (%@) — mở ở chế độ chỉ đọc để tránh hỏng file."
        case .imagePreviewReadOnly: return "Xem trước ảnh (chỉ đọc)"
        case .largeFileNotice: return "File văn bản lớn (%@) — tạm mở chỉ đọc để tránh giật lag hoặc thoát app."
        case .openAnyway: return "Vẫn mở để sửa"

        case .commandPaletteTitle: return "Command Palette"
        case .commandPalettePlaceholder: return "Gõ lệnh hoặc tên file..."
        case .commandsSection: return "Lệnh nhanh"
        case .filesSection: return "File trong workspace"

        case .settingsTitle: return "Cài đặt"
        case .sectionGeneral: return "Chung"
        case .language: return "Ngôn ngữ"
        case .forcePadLayout: return "Ép giao diện iPadOS"
        case .showHiddenFiles: return "Hiện file ẩn (dotfiles)"
        case .parentFolderHint: return "Thư mục cha"
        case .sectionEditor: return "Trình soạn thảo"
        case .theme: return "Giao diện (Theme)"
        case .fontSize: return "Cỡ chữ"
        case .lineNumbers: return "Hiện số dòng"
        case .invisibleCharacters: return "Hiện ký tự ẩn"
        case .quickActionBar: return "Thanh phím tắt nhanh"
        case .tabWidth: return "Độ rộng Tab"
        case .spacesForTab: return "Dùng khoảng trắng thay Tab"
        case .sectionExtensions: return "Mô-đun mở rộng (sắp tới)"
        case .soonBadge: return "Sắp có"
        case .extTerminal: return "Terminal & Remote SSH"
        case .extThemes: return "Nhập Theme JSON tuỳ chỉnh"
        case .sectionAbout: return "Thông tin"
        case .version: return "Phiên bản"

        case .sourceControlTitle: return "Source Control"
        case .gitNotARepo: return "Thư mục hiện tại chưa phải là Git repository (.git)."
        case .gitBranch: return "Nhánh"
        case .gitRemote: return "Remote"
        case .gitTokenSection: return "Xác thực Git (Keychain)"
        case .gitHostPlaceholder: return "github.com"
        case .gitTokenPlaceholder: return "Personal Access Token"
        case .gitSaveToken: return "Lưu Token"
        case .gitTokenSaved: return "Đã lưu Token vào Keychain."
        case .gitCommitSection: return "Commit"
        case .gitCommitMessagePlaceholder: return "Nhập nội dung commit..."
        case .gitCommit: return "Commit"
        case .gitChangesSection: return "Thay đổi"
        case .gitStagedSection: return "Đã stage"
        case .gitIdentitySection: return "Danh tính Git"
        case .gitAuthorNamePlaceholder: return "Tên tác giả (user.name)"
        case .gitAuthorEmailPlaceholder: return "Email (user.email)"
        case .gitIdentityHint: return "Cần nhập tên và email để commit."
        case .gitNoChanges: return "Working tree sạch hoặc chưa có thay đổi."
        case .gitDiffTitle: return "Diff"
        case .gitNoDiff: return "Chưa có dữ liệu diff."
        case .gitRefresh: return "Làm mới"
        case .gitStage: return "Stage"
        case .gitStageAll: return "Stage tất cả"
        case .gitHistorySection: return "Lịch sử commit"
        case .gitNoCommits: return "Chưa có commit nào."
        case .gitBranchesSection: return "Chuyển nhánh"
        case .gitCloneSection: return "Clone Repository"
        case .gitCloneURLPlaceholder: return "https://github.com/user/repo.git"
        case .gitCloneFolderPlaceholder: return "Tên thư mục (tuỳ chọn)"
        case .gitClone: return "Clone"
        case .gitInvalidURL: return "URL repository không hợp lệ."
        case .gitPush: return "Push"
        case .gitFetch: return "Fetch"
        case .gitPushDone: return "Đã push lên remote."
        case .gitFetchDone: return "Đã fetch từ remote."

        case .terminalTitle: return "Terminal"
        case .terminalLocal: return "Local"
        case .terminalClear: return "Xoá màn hình"
        case .sshTitle: return "SSH"
        case .sshSavedHosts: return "Host đã lưu"
        case .sshNewHost: return "Kết nối SSH mới"
        case .sshNamePlaceholder: return "Tên gợi nhớ (tuỳ chọn)"
        case .sshHostPlaceholder: return "Hostname hoặc IP"
        case .sshPortPlaceholder: return "Port (22)"
        case .sshUsernamePlaceholder: return "Username"
        case .sshPasswordPlaceholder: return "Mật khẩu (lưu Keychain)"
        case .sshConnect: return "Kết nối"
        case .sshSaveAndConnect: return "Lưu & Kết nối"
        case .sshDisconnect: return "Ngắt kết nối"
        case .sshConnecting: return "Đang kết nối"
        case .sshFailed: return "Lỗi SSH"
        case .sshAuthMethod: return "Xác thực"
        case .sshAuthPassword: return "Mật khẩu"
        case .sshAuthKey: return "SSH Key"
        case .sshKeyHint: return "Dán OpenSSH Ed25519 private key (không passphrase) hoặc Base64 32-byte seed."
        case .sshSecuritySection: return "Bảo mật Host Key (TOFU)"
        case .sshResetKnownHosts: return "Xoá toàn bộ Known Hosts"
        case .sshKnownHostsCleared: return "Đã xoá danh sách fingerprint đã lưu."
        case .sshEditHost: return "Sửa"
        case .sshUpdateAndConnect: return "Cập nhật & Kết nối"
        case .sshKnownHostsEmpty: return "Chưa có host key nào được lưu."
        case .sshSftpLabel: return "SFTP"
        case .sftpSaved: return "Đã lưu file lên server."
        case .sftpBack: return "Quay lại"

        case .errReadFolder: return "Không đọc được thư mục: %@"
        case .errCreateFile: return "Không tạo được file: %@"
        case .errCreateFolder: return "Không tạo được thư mục: %@"
        case .errRename: return "Không đổi tên được: %@"
        case .errDelete: return "Không xoá được: %@"
        case .errOpenFile: return "Không mở được file %@: %@"
        case .errSaveFailed: return "Lưu thất bại: %@"
        }
    }

    private static func en(_ key: L10nKey) -> String {
        switch key {
        case .explorerTitle: return "Explorer"
        case .editorTitle: return "Editor"
        case .emptyNoFolder: return "No folder open. Tap + to open a file or folder."
        case .emptyFolder: return "This folder is empty. Tap + to create a new file."
        case .folderReadErrorTitle: return "Folder Read Error"
        case .openFile: return "Open File"
        case .openFolder: return "Open Folder"
        case .newFile: return "New File"
        case .newFolder: return "New Folder"
        case .newFilePlaceholder: return "e.g. main.swift"
        case .newFolderPlaceholder: return "e.g. Sources"
        case .rename: return "Rename"
        case .renamePlaceholder: return "New name"
        case .copyItem: return "Copy"
        case .pasteItem: return "Paste"
        case .duplicateItem: return "Duplicate"
        case .copyPath: return "Copy Path"
        case .openAsWorkspace: return "Open as Workspace"
        case .delete: return "Delete"
        case .deleteConfirmTitle: return "Confirm Delete"
        case .deleteConfirmMessage: return "Are you sure you want to delete \"%@\"?"
        case .create: return "Create"
        case .cancel: return "Cancel"
        case .save: return "Save"
        case .done: return "Done"
        case .ok: return "OK"
        case .notice: return "Notice"
        case .emptyStateHint: return "Pick a file in Explorer or tap + to open a file or folder."
        case .recentWorkspaces: return "Recent Workspaces"
        case .clearRecents: return "Clear Recents"

        case .unsavedTitle: return "Unsaved Changes"
        case .unsavedMessage: return "\"%@\" has unsaved changes. What would you like to do?"
        case .saveAndClose: return "Save & Close"
        case .discardChanges: return "Discard"
        case .moveLeft: return "Move Left"
        case .moveRight: return "Move Right"
        case .closeOthers: return "Close Others"
        case .closeAll: return "Close All"
        case .splitEditor: return "Split Editor"
        case .closeSplit: return "Close Split"

        case .find: return "Find"
        case .replace: return "Replace"
        case .replaceAll: return "All"
        case .findPlaceholder: return "Find..."
        case .replacePlaceholder: return "Replace with..."
        case .noMatches: return "0"
        case .globalSearchTitle: return "Search Workspace"
        case .globalSearchPlaceholder: return "Search text across all files..."
        case .globalSearchEmpty: return "Enter a query to search across all workspace files."
        case .globalSearchNoResults: return "No matches found."
        case .globalSearchCapReached: return "Showing first 200 results."
        case .binaryFileNotice: return "Binary file (%@) — opened read-only to avoid corruption."
        case .imagePreviewReadOnly: return "Image preview (read-only)"
        case .largeFileNotice: return "Large text file (%@) — paused to avoid UI lag or memory pressure."
        case .openAnyway: return "Open Anyway"

        case .commandPaletteTitle: return "Command Palette"
        case .commandPalettePlaceholder: return "Type a command or file name..."
        case .commandsSection: return "Commands"
        case .filesSection: return "Workspace Files"

        case .settingsTitle: return "Settings"
        case .sectionGeneral: return "General"
        case .language: return "Language"
        case .forcePadLayout: return "Force iPadOS Layout"
        case .showHiddenFiles: return "Show Hidden Files (dotfiles)"
        case .parentFolderHint: return "Parent folder"
        case .sectionEditor: return "Editor"
        case .theme: return "Theme"
        case .fontSize: return "Font Size"
        case .lineNumbers: return "Line Numbers"
        case .invisibleCharacters: return "Invisible Characters"
        case .quickActionBar: return "Keyboard Quick-Action Bar"
        case .tabWidth: return "Tab Width"
        case .spacesForTab: return "Spaces for Tab"
        case .sectionExtensions: return "Extensions (Coming Soon)"
        case .soonBadge: return "Soon"
        case .extTerminal: return "Terminal & Remote SSH"
        case .extThemes: return "Import Custom JSON Themes"
        case .sectionAbout: return "About"
        case .version: return "Version"

        case .sourceControlTitle: return "Source Control"
        case .gitNotARepo: return "Current folder is not a Git repository (.git)."
        case .gitBranch: return "Branch"
        case .gitRemote: return "Remote"
        case .gitTokenSection: return "Git Auth (Keychain)"
        case .gitHostPlaceholder: return "github.com"
        case .gitTokenPlaceholder: return "Personal Access Token"
        case .gitSaveToken: return "Save Token"
        case .gitTokenSaved: return "Token saved to Keychain."
        case .gitCommitSection: return "Commit"
        case .gitCommitMessagePlaceholder: return "Commit message..."
        case .gitCommit: return "Commit"
        case .gitChangesSection: return "Changes"
        case .gitStagedSection: return "Staged"
        case .gitIdentitySection: return "Git Identity"
        case .gitAuthorNamePlaceholder: return "Author name (user.name)"
        case .gitAuthorEmailPlaceholder: return "Email (user.email)"
        case .gitIdentityHint: return "Name and email are required to commit."
        case .gitNoChanges: return "Working tree is clean or no changes detected."
        case .gitDiffTitle: return "Diff"
        case .gitNoDiff: return "No diff data."
        case .gitRefresh: return "Refresh"
        case .gitStage: return "Stage"
        case .gitStageAll: return "Stage All"
        case .gitHistorySection: return "Recent Commits"
        case .gitNoCommits: return "No commits yet."
        case .gitBranchesSection: return "Switch Branch"
        case .gitCloneSection: return "Clone Repository"
        case .gitCloneURLPlaceholder: return "https://github.com/user/repo.git"
        case .gitCloneFolderPlaceholder: return "Folder name (optional)"
        case .gitClone: return "Clone"
        case .gitInvalidURL: return "Invalid repository URL."
        case .gitPush: return "Push"
        case .gitFetch: return "Fetch"
        case .gitPushDone: return "Pushed to remote."
        case .gitFetchDone: return "Fetched from remote."

        case .terminalTitle: return "Terminal"
        case .terminalLocal: return "Local"
        case .terminalClear: return "Clear"
        case .sshTitle: return "SSH"
        case .sshSavedHosts: return "Saved Hosts"
        case .sshNewHost: return "New SSH Host"
        case .sshNamePlaceholder: return "Label (optional)"
        case .sshHostPlaceholder: return "Hostname or IP"
        case .sshPortPlaceholder: return "Port (22)"
        case .sshUsernamePlaceholder: return "Username"
        case .sshPasswordPlaceholder: return "Password (Keychain)"
        case .sshConnect: return "Connect"
        case .sshSaveAndConnect: return "Save & Connect"
        case .sshDisconnect: return "Disconnect"
        case .sshConnecting: return "Connecting"
        case .sshFailed: return "SSH Error"
        case .sshAuthMethod: return "Auth"
        case .sshAuthPassword: return "Password"
        case .sshAuthKey: return "SSH Key"
        case .sshKeyHint: return "Paste an unencrypted OpenSSH Ed25519 private key or 32-byte Base64 seed."
        case .sshSecuritySection: return "Host Key Security (TOFU)"
        case .sshResetKnownHosts: return "Reset Known Hosts"
        case .sshKnownHostsCleared: return "Saved host fingerprints cleared."
        case .sshEditHost: return "Edit"
        case .sshUpdateAndConnect: return "Update & Connect"
        case .sshKnownHostsEmpty: return "No saved host keys yet."
        case .sshSftpLabel: return "SFTP"
        case .sftpSaved: return "Saved file to remote host."
        case .sftpBack: return "Back"

        case .errReadFolder: return "Failed to read folder: %@"
        case .errCreateFile: return "Failed to create file: %@"
        case .errCreateFolder: return "Failed to create folder: %@"
        case .errRename: return "Failed to rename: %@"
        case .errDelete: return "Failed to delete: %@"
        case .errOpenFile: return "Failed to open file %@: %@"
        case .errSaveFailed: return "Save failed: %@"
        }
    }
}
