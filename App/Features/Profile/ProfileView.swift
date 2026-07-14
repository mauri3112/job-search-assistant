import SwiftUI

struct ProfileView: View {
    @Bindable var model: ProfileViewModel

    var body: some View {
        VStack(spacing: 0) {
            header
            if let banner = model.bannerMessage {
                InlineBanner(message: banner)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
            }
            OperationStatusView(state: model.operation, onCancel: model.cancelOperation)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            VSplitView {
                documentsWorkspace
                    .frame(minHeight: 260, idealHeight: 330)
                profileWorkspace
                    .frame(minHeight: 300, idealHeight: 390)
            }
        }
        .navigationTitle("Profile")
        .sheet(isPresented: $model.showsScanPreflight) {
            ScanPreflightView(model: model)
        }
        .sheet(isPresented: $model.showsPatchReview) {
            ProfilePatchReviewView(model: model)
        }
        .sheet(isPresented: $model.showsHistory) {
            ProfileHistoryView(model: model)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Professional profile")
                    .font(.title2.weight(.semibold))
                Text("Local evidence, reviewed changes, and an immutable version history")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.showsHistory = true
            } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
            .help("Review previous profile versions")
            .accessibilityIdentifier("profile.history")

            Button {
                model.beginScan()
            } label: {
                Label("Scan documents", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.enabledDocuments.isEmpty)
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .help("Analyze enabled documents and review proposed changes")
            .accessibilityIdentifier("profile.scan")
        }
        .padding(16)
    }

    private var documentsWorkspace: some View {
        HSplitView {
            documentLibrary
                .frame(minWidth: 310, idealWidth: 390)
            documentPreview
                .frame(minWidth: 360)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var documentLibrary: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Documents", subtitle: "\(model.documents.count) stored locally") {
                Menu {
                    Button("Import CV") { model.addMockDocument(kind: .cv) }
                    Button("Import supporting document") { model.addMockDocument(kind: .supporting) }
                } label: {
                    Label("Import", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .help("Import a PDF, HTML file, image, or photo")
                .accessibilityIdentifier("profile.import")
            }
            if model.documents.isEmpty {
                EmptyPaneView(
                    title: "No documents",
                    systemImage: "doc.badge.plus",
                    description: "Import a CV to begin building your profile."
                )
            } else {
                List(selection: $model.selectedDocumentID) {
                    ForEach(DocumentKind.allCases.filter { $0 != .photo }, id: \.self) { kind in
                        let documents = model.documents.filter { $0.kind == kind }
                        if !documents.isEmpty {
                            Section(kind == .cv ? "CVs" : "Supporting documents") {
                                ForEach(documents) { document in
                                    DocumentRow(document: document) {
                                        model.toggleDocument(document.id)
                                    }
                                    .tag(document.id)
                                    .contextMenu {
                                        if document.kind == .cv {
                                            Button("Make primary") { model.makePrimary(document.id) }
                                                .disabled(document.isPrimary)
                                        }
                                        Button(document.isEnabled ? "Disable" : "Enable") {
                                            model.toggleDocument(document.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
                .accessibilityIdentifier("profile.documentList")
            }
        }
    }

    @ViewBuilder
    private var documentPreview: some View {
        if let id = model.selectedDocumentID,
            let document = model.documents.first(where: { $0.id == id })
        {
            VStack(spacing: 0) {
                PaneHeader(title: document.name, subtitle: document.detail) {
                    if document.kind == .cv {
                        Button(document.isPrimary ? "Primary CV" : "Make primary") {
                            model.makePrimary(document.id)
                        }
                        .disabled(document.isPrimary)
                        .help("Use this CV by default when preparing applications")
                    }
                    Button(role: .destructive) {
                        model.removeSelectedDocument()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Remove this document from the local library")
                    .accessibilityLabel("Remove document")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .top, spacing: 16) {
                            Image(systemName: document.kind.systemImage)
                                .font(.system(size: 34))
                                .foregroundStyle(.tint)
                                .frame(width: 58, height: 72)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 7) {
                                Label(
                                    document.isEnabled ? "Included in profile scans" : "Excluded from profile scans",
                                    systemImage: document.isEnabled ? "checkmark.circle.fill" : "circle.slash")
                                Text("Tags: \(document.tags.joined(separator: ", "))")
                                    .foregroundStyle(.secondary)
                                Text(
                                    "The real document service will render PDFKit or sanitized HTML here. This preview state exercises selection and metadata without reading files from SwiftUI."
                                )
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                        Text("Extracted text preview")
                            .font(.headline)
                        Text(
                            "Product engineer with experience creating accessible native applications, collaborating with design and research, and delivering complex features from discovery through launch…"
                        )
                        .textSelection(.enabled)
                        .lineSpacing(4)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityIdentifier("profile.documentPreview")
        } else {
            EmptyPaneView(
                title: "Select a document",
                systemImage: "doc.text.magnifyingglass",
                description: "Choose a CV or supporting document to review its metadata and extracted text."
            )
        }
    }

    private var profileWorkspace: some View {
        TabView(selection: $model.selectedProfileTab) {
            ProfileEditorView(model: model)
                .tabItem { Label("Profile", systemImage: "person.text.rectangle") }
                .tag(0)
            ProfileChatView(model: model)
                .tabItem { Label("Profile Chat", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(1)
        }
        .padding(.top, 4)
        .accessibilityIdentifier("profile.workspaceTabs")
    }
}

private struct DocumentRow: View {
    let document: ProfileDocument
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: document.isEnabled ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(document.isEnabled ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(document.isEnabled ? "Exclude from scans" : "Include in scans")
            .accessibilityLabel(document.isEnabled ? "Disable \(document.name)" : "Enable \(document.name)")
            Image(systemName: document.kind.systemImage)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(document.name)
                        .lineLimit(1)
                    if document.isPrimary {
                        Text("PRIMARY")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tint)
                    }
                }
                Text(document.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct ProfileEditorView: View {
    @Bindable var model: ProfileViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(.quaternary)
                        if model.hasPhoto {
                            Image(systemName: "person.crop.square.fill")
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(.secondary)
                                .padding(10)
                        } else {
                            Image(systemName: "person.crop.square.badge.plus")
                                .font(.title)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Profile photo")
                            .font(.headline)
                        Text(
                            model.hasPhoto
                                ? "Local photo · ready for application packages" : "No profile photo selected"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Button(model.hasPhoto ? "Remove photo" : "Add sample photo") {
                            model.togglePhoto()
                        }
                        .controlSize(.small)
                        .accessibilityIdentifier("profile.photo.toggle")
                    }
                    Spacer()
                }
                .padding(.vertical, 12)
                Divider()
                ForEach(model.fields) { field in
                    ProfileFieldRow(field: field) { newValue in
                        model.updateField(field.id, value: newValue)
                    }
                    if field.id != model.fields.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .accessibilityIdentifier("profile.fieldEditor")
    }
}

private struct ProfileFieldRow: View {
    let field: ProfileField
    let onCommit: (String) -> Void
    @State private var value: String

    init(field: ProfileField, onCommit: @escaping (String) -> Void) {
        self.field = field
        self.onCommit = onCommit
        _value = State(initialValue: field.value)
    }

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 6) {
            GridRow {
                Text(field.label)
                    .font(.headline)
                    .frame(width: 130, alignment: .leading)
                VStack(alignment: .leading, spacing: 7) {
                    TextField(field.label, text: $value, axis: .vertical)
                        .textFieldStyle(.plain)
                        .onSubmit { onCommit(value) }
                        .onChange(of: value) { _, newValue in onCommit(newValue) }
                        .onChange(of: field.value) { _, newValue in
                            if value != newValue { value = newValue }
                        }
                        .accessibilityIdentifier("profile.field.\(field.label)")
                    HStack(spacing: 6) {
                        Label(field.authority.rawValue, systemImage: field.authority.systemImage)
                        Text("·")
                        Text(field.evidence)
                        if field.authority == .inferred {
                            Text("· \(field.confidence, format: .percent.precision(.fractionLength(0))) confidence")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 12)
    }
}

private struct ProfileChatView: View {
    @Bindable var model: ProfileViewModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(model.messages) { message in
                            ChatBubble(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: model.messages.count) {
                    if let id = model.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
            Divider()
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask about your profile or describe a correction…", text: $model.chatDraft, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await model.sendChat() } }
                    .accessibilityIdentifier("profile.chatInput")
                Button {
                    Task { await model.sendChat() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(model.chatDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Send message")
                .accessibilityLabel("Send profile message")
                .accessibilityIdentifier("profile.chatSend")
            }
            .padding(12)
        }
    }
}

private struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 80) }
            Text(message.text)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    message.role == .user ? Color.accentColor : Color(nsColor: .controlBackgroundColor),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .foregroundStyle(message.role == .user ? .white : .primary)
            if message.role == .assistant { Spacer(minLength: 80) }
        }
    }
}

private struct ScanPreflightView: View {
    @Bindable var model: ProfileViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Scan profile documents", systemImage: "sparkles")
                .font(.title2.weight(.semibold))
            Text(
                "The enabled files below will be analyzed. Nothing is changed until you review and apply individual proposals."
            )
            .foregroundStyle(.secondary)
            GroupBox("Included documents") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.enabledDocuments) { document in
                        Label(document.name, systemImage: document.kind.systemImage)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            Label(
                "Confirmed values are protected and conflicting proposals start unselected.",
                systemImage: "checkmark.shield"
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            Spacer()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Start scan") {
                    model.startScan()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("profile.scan.confirm")
            }
        }
        .padding(24)
        .frame(width: 560, height: 390)
    }
}

private struct ProfilePatchReviewView: View {
    @Bindable var model: ProfileViewModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Review proposed changes", subtitle: "Only selected changes create a new profile version")
            {
                Button("Select safe changes") { model.selectAllSafePatches() }
                    .help("Select all proposals that do not conflict with confirmed values")
            }
            if !model.scanWarnings.isEmpty {
                VStack(spacing: 6) {
                    ForEach(model.scanWarnings, id: \.self) { warning in
                        InlineBanner(message: warning, systemImage: "exclamationmark.triangle.fill", tint: .orange)
                    }
                }
                .padding(12)
            }
            List {
                ForEach($model.pendingPatches) { $patch in
                    HStack(alignment: .top, spacing: 12) {
                        Toggle("", isOn: $patch.isSelected)
                            .labelsHidden()
                            .disabled(patch.conflictsWithConfirmedValue)
                            .accessibilityLabel("Apply change to \(patch.fieldName)")
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(patch.fieldName)
                                    .font(.headline)
                                if patch.conflictsWithConfirmedValue {
                                    Label("Confirmed value conflict", systemImage: "lock.fill")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                            }
                            LabeledContent("Current", value: patch.previousValue)
                            LabeledContent("Proposed", value: patch.proposedValue)
                            Label(patch.evidence, systemImage: "quote.bubble")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            Divider()
            HStack {
                Button("Reject all", role: .destructive) { model.rejectPatches() }
                    .accessibilityIdentifier("profile.patch.reject")
                Spacer()
                Text("\(model.pendingPatches.filter(\.isSelected).count) selected")
                    .foregroundStyle(.secondary)
                Button("Apply selected") { model.applySelectedPatches() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.pendingPatches.contains(where: \.isSelected))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("profile.patch.apply")
            }
            .padding(14)
        }
        .frame(minWidth: 680, minHeight: 520)
    }
}

private struct ProfileHistoryView: View {
    @Bindable var model: ProfileViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Profile history", subtitle: "Immutable local versions") {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            List(model.history) { version in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Version \(version.version) · \(version.summary)")
                            .font(.headline)
                        Text("\(version.source) · \(version.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 7)
            }
        }
        .frame(width: 600, height: 440)
    }
}
