import SwiftUI

struct ApplicationPreparationView: View {
    @Bindable var model: ApplicationPreparationViewModel
    let onClose: () -> Void
    @State private var confirmsRegeneration = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if let banner = model.bannerMessage {
                InlineBanner(message: banner)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }
            OperationStatusView(state: model.operation)
                .padding(.horizontal, 14)
                .padding(.top, 8)
            if let draft = model.draft, let job = model.job {
                HSplitView {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            requirementsSection(draft: draft)
                            documentsSection(draft: draft)
                            draftsSection(draft: draft, job: job)
                            outputSection(draft: draft)
                        }
                        .padding(18)
                    }
                    .frame(minWidth: 550, idealWidth: 700)
                    outputPreview(draft: draft)
                        .frame(minWidth: 320, idealWidth: 400)
                }
            } else {
                ProgressView("Preparing draft…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            footer
        }
        .frame(minWidth: 980, minHeight: 680)
        .interactiveDismissDisabled(model.operation.isLoading)
        .accessibilityIdentifier("application.preparation")
        .confirmationDialog(
            "Regenerate cover letter?",
            isPresented: $confirmsRegeneration,
            titleVisibility: .visible
        ) {
            Button("Regenerate", role: .destructive) {
                Task { await model.generateLetter() }
            }
            Button("Keep current draft", role: .cancel) {}
        } message: {
            Text("Regenerating replaces the current edited draft. This cannot be undone.")
        }
    }

    private var header: some View {
        PaneHeader(
            title: "Prepare application files",
            subtitle: model.job.map { "\($0.company) · \($0.title)" }
        ) {
            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .disabled(model.operation.isLoading)
        }
    }

    private func requirementsSection(draft: PreparationDraft) -> some View {
        GroupBox {
            VStack(spacing: 10) {
                ForEach(draft.requirements) { requirement in
                    HStack(alignment: .top) {
                        Button {
                            guard var updated = model.draft,
                                let index = updated.requirements.firstIndex(where: { $0.id == requirement.id })
                            else { return }
                            updated.requirements[index].isSatisfied.toggle()
                            model.draft = updated
                        } label: {
                            Image(systemName: requirement.isSatisfied ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(requirement.isSatisfied ? .green : .secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            "Mark \(requirement.title) \(requirement.isSatisfied ? "not satisfied" : "satisfied")")
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(requirement.title)
                                    .fontWeight(.medium)
                                if !requirement.isRequired {
                                    Text("OPTIONAL")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Text(requirement.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
            .padding(.vertical, 4)
        } label: {
            Label("Requirements", systemImage: "checklist")
        }
    }

    private func documentsSection(draft: PreparationDraft) -> some View {
        GroupBox {
            VStack(spacing: 0) {
                ForEach(Array(draft.documents.enumerated()), id: \.element.id) { index, item in
                    ApplicationDocumentRow(
                        item: item,
                        canMoveUp: index > 0,
                        canMoveDown: index < draft.documents.count - 1,
                        onToggle: {
                            guard var updated = model.draft,
                                let itemIndex = updated.documents.firstIndex(where: { $0.id == item.id })
                            else { return }
                            updated.documents[itemIndex].isIncluded.toggle()
                            model.draft = updated
                        },
                        onFilename: { filename in
                            guard var updated = model.draft,
                                let itemIndex = updated.documents.firstIndex(where: { $0.id == item.id })
                            else { return }
                            updated.documents[itemIndex].filename = filename
                            model.draft = updated
                        },
                        onMoveUp: { model.moveDocument(from: index, by: -1) },
                        onMoveDown: { model.moveDocument(from: index, by: 1) }
                    )
                    .draggable(item.id.uuidString) {
                        Label(item.name, systemImage: item.kind.systemImage)
                            .padding(8)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .dropDestination(for: String.self) { identifiers, _ in
                        guard let identifier = identifiers.first,
                            let sourceID = UUID(uuidString: identifier)
                        else { return false }
                        model.moveDocument(sourceID, before: item.id)
                        return true
                    }
                    if item.id != draft.documents.last?.id { Divider() }
                }
            }
        } label: {
            Label("Documents", systemImage: "doc.on.doc")
        }
    }

    private func draftsSection(draft: PreparationDraft, job: JobListing) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Cover letter")
                        .fontWeight(.medium)
                    Spacer()
                    if draft.drafts.first?.isGenerated == true {
                        Label("Generated · edited locally", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button(draft.drafts.first?.isGenerated == true ? "Regenerate…" : "Generate cover letter") {
                        if draft.drafts.first?.isGenerated == true {
                            confirmsRegeneration = true
                        } else {
                            Task { await model.generateLetter() }
                        }
                    }
                    .disabled(model.operation.isLoading)
                    .help("AI generation is a separate explicit action and never runs during scheduling")
                    .accessibilityIdentifier("application.generateLetter")
                }
                if let letter = draft.drafts.first {
                    TextEditor(text: letterBinding(letter.id))
                        .frame(minHeight: 180)
                        .font(.body)
                        .padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                        .overlay {
                            if letter.body.isEmpty {
                                Text("Generate a cover letter, or write one here.")
                                    .foregroundStyle(.tertiary)
                                    .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel("Cover letter editor for \(job.company)")
                        .accessibilityIdentifier("application.letterEditor")
                }
            }
            .padding(.vertical, 4)
        } label: {
            Label("Drafts", systemImage: "square.and.pencil")
        }
    }

    private func outputSection(draft: PreparationDraft) -> some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text("Format")
                    Picker("Format", selection: outputModeBinding) {
                        ForEach(ApplicationOutputMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                GridRow {
                    Text("Folder name")
                    TextField("Application folder", text: folderNameBinding)
                        .accessibilityIdentifier("application.folderName")
                }
                GridRow {
                    Text("Location")
                    HStack {
                        Text(draft.outputLocation)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Choose…") {
                            guard var updated = model.draft else { return }
                            updated.outputLocation = "~/Documents/Job Applications"
                            model.draft = updated
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        } label: {
            Label("Output", systemImage: "folder")
        }
    }

    private func outputPreview(draft: PreparationDraft) -> some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Package preview", subtitle: "Employer order") {
                EmptyView()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(draft.folderName)
                        .font(.headline)
                    ForEach(Array(draft.documents.filter(\.isIncluded).enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            Image(systemName: item.kind.systemImage)
                                .foregroundStyle(.tint)
                            Text(item.filename)
                                .lineLimit(2)
                        }
                    }
                    if draft.drafts.first?.body.isEmpty == false {
                        HStack(spacing: 10) {
                            Text("+")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            Image(systemName: "envelope")
                                .foregroundStyle(.tint)
                            Text("Cover_Letter.pdf")
                        }
                    }
                    Divider()
                    Label("Original documents remain unchanged", systemImage: "lock.doc")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label("Existing folders receive a numbered suffix", systemImage: "plus.square.on.square")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let completedLocation = model.completedLocation {
                        InlineBanner(message: completedLocation, systemImage: "folder.badge.checkmark", tint: .green)
                        Button {
                            model.revealCompletedPackage()
                        } label: {
                            Label("Reveal in Finder", systemImage: "finder")
                        }
                        .accessibilityIdentifier("application.reveal")
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var footer: some View {
        HStack {
            Text("No files are written until you choose Build package.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Cancel", role: .cancel, action: onClose)
                .disabled(model.operation.isLoading)
            Button {
                Task { await model.build() }
            } label: {
                Label("Build package", systemImage: "hammer")
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.draft == nil || model.operation.isLoading)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("application.build")
        }
        .padding(14)
        .background(.bar)
    }

    private func letterBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { model.draft?.drafts.first(where: { $0.id == id })?.body ?? "" },
            set: { value in
                guard var updated = model.draft,
                    let index = updated.drafts.firstIndex(where: { $0.id == id })
                else { return }
                updated.drafts[index].body = value
                model.draft = updated
            }
        )
    }

    private var outputModeBinding: Binding<ApplicationOutputMode> {
        Binding(
            get: { model.draft?.outputMode ?? .both },
            set: { value in
                guard var updated = model.draft else { return }
                updated.outputMode = value
                model.draft = updated
            }
        )
    }

    private var folderNameBinding: Binding<String> {
        Binding(
            get: { model.draft?.folderName ?? "" },
            set: { value in
                guard var updated = model.draft else { return }
                updated.folderName = value
                model.draft = updated
            }
        )
    }
}

private struct ApplicationDocumentRow: View {
    let item: ApplicationDocumentItem
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onToggle: () -> Void
    let onFilename: (String) -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    @State private var filename: String

    init(
        item: ApplicationDocumentItem,
        canMoveUp: Bool,
        canMoveDown: Bool,
        onToggle: @escaping () -> Void,
        onFilename: @escaping (String) -> Void,
        onMoveUp: @escaping () -> Void,
        onMoveDown: @escaping () -> Void
    ) {
        self.item = item
        self.canMoveUp = canMoveUp
        self.canMoveDown = canMoveDown
        self.onToggle = onToggle
        self.onFilename = onFilename
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
        _filename = State(initialValue: item.filename)
    }

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { item.isIncluded }, set: { _ in onToggle() }))
                .labelsHidden()
                .accessibilityLabel("Include \(item.name)")
            Image(systemName: item.kind.systemImage)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .fontWeight(.medium)
                TextField("Output filename", text: $filename)
                    .font(.caption.monospaced())
                    .textFieldStyle(.plain)
                    .onChange(of: filename) { _, value in onFilename(value) }
                    .accessibilityLabel("Output filename for \(item.name)")
            }
            Spacer()
            ControlGroup {
                Button(action: onMoveUp) { Image(systemName: "chevron.up") }
                    .disabled(!canMoveUp)
                    .help("Move earlier")
                Button(action: onMoveDown) { Image(systemName: "chevron.down") }
                    .disabled(!canMoveDown)
                    .help("Move later")
            }
            .controlGroupStyle(.navigation)
        }
        .padding(.vertical, 8)
    }
}
