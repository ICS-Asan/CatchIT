import SwiftUI
import UniformTypeIdentifiers

struct BackupTab: View {
    @Environment(AppState.self) private var appState

    @State private var isExporting = false
    @State private var isImporting = false
    @State private var importedBundle: BackupBundle?
    @State private var showImportConfirm = false
    @State private var errorMessage: String?
    @State private var lastImportSummary: String?

    private var exportDocument: BackupDocument {
        BackupDocument(bundle: appState.makeBackupBundle())
    }

    private var defaultFilename: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "catchit-backup-\(formatter.string(from: Date()))"
    }

    var body: some View {
        Form {
            Section("Export") {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("백업 파일로 내보내기").font(.callout)
                        Text("북마크 \(appState.bookmarks.count)개 · 소스 on/off · 새로고침 주기")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Export…") { isExporting = true }
                        .buttonStyle(.borderedProminent)
                }
            }

            Section("Import") {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("백업 파일에서 복원").font(.callout)
                        Text("불러올 때 \"합치기\" 또는 \"덮어쓰기\" 선택")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Import…") { isImporting = true }
                        .buttonStyle(.bordered)
                }
                if let lastImportSummary {
                    Text(lastImportSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Text("회사·개인 맥북 간 데이터 이동에 활용하세요. 파일은 iCloud Drive·AirDrop 등으로 옮기시면 됩니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: defaultFilename
        ) { result in
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            } else {
                errorMessage = nil
            }
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.json]
        ) { result in
            handleImport(result)
        }
        .confirmationDialog(
            "어떻게 가져올까요?",
            isPresented: $showImportConfirm,
            presenting: importedBundle
        ) { bundle in
            Button("합치기 (기존 데이터 보존)") {
                Task {
                    await appState.importBundle(bundle, strategy: .merge)
                    lastImportSummary = "합쳤습니다 — 북마크 총 \(appState.bookmarks.count)개"
                }
            }
            Button("덮어쓰기 (현재 데이터 교체)", role: .destructive) {
                Task {
                    await appState.importBundle(bundle, strategy: .replace)
                    lastImportSummary = "덮어썼습니다 — 북마크 \(appState.bookmarks.count)개"
                }
            }
            Button("취소", role: .cancel) {}
        } message: { bundle in
            Text("백업 정보: 북마크 \(bundle.bookmarks.count)개 · 내보낸 시각 \(bundle.exportedAt.formatted(date: .abbreviated, time: .shortened))")
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            // Sandbox: 사용자 선택 파일은 security-scoped resource 접근 필요.
            let needsAccess = url.startAccessingSecurityScopedResource()
            defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }

            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                let bundle = try decoder.decode(BackupBundle.self, from: data)
                guard bundle.schemaVersion == BackupBundle.currentSchemaVersion else {
                    errorMessage = "지원하지 않는 스키마 버전 (v\(bundle.schemaVersion))"
                    return
                }
                errorMessage = nil
                importedBundle = bundle
                showImportConfirm = true
            } catch {
                errorMessage = "파일을 읽을 수 없습니다: \(error.localizedDescription)"
            }

        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}
