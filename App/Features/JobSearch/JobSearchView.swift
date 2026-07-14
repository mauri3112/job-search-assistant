import SwiftUI

struct JobSearchView: View {
    @Bindable var model: JobSearchViewModel
    @Bindable var profile: ProfileViewModel
    @Bindable var applications: ApplicationPreparationViewModel

    var body: some View {
        VStack(spacing: 0) {
            searchHeader
            filterBar
            if let banner = model.bannerMessage {
                InlineBanner(message: banner)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
            }
            if !model.warnings.isEmpty {
                InlineBanner(
                    message:
                        "\(model.warnings.count) source warning\(model.warnings.count == 1 ? "" : "s"). Open run history for details.",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                )
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            OperationStatusView(state: model.operation, onCancel: model.cancelSearch)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            HSplitView {
                resultsPane
                    .frame(minWidth: 580, idealWidth: 750)
                detailsPane
                    .frame(minWidth: 360, idealWidth: 440)
            }
        }
        .navigationTitle("Job Search")
        .sheet(isPresented: $model.showsSearchSettings) {
            SearchSettingsView(model: model)
        }
        .sheet(isPresented: $model.showsRunHistory) {
            SearchRunHistoryView(model: model)
        }
        .sheet(isPresented: $model.showsPreparation) {
            ApplicationPreparationView(model: applications) {
                model.showsPreparation = false
            }
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Job Search")
                    .font(.title2.weight(.semibold))
                Text("Discover public listings, compare fit, and keep your decisions local")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.showsRunHistory = true
            } label: {
                Label("Run history", systemImage: "clock")
            }
            .help("Review completed, partial, and cancelled search runs")
            .accessibilityIdentifier("search.history")
            Button {
                model.showsSearchSettings = true
            } label: {
                Label("Search settings", systemImage: "slider.horizontal.3")
            }
            .help("Configure search terms and public sources")
            .accessibilityIdentifier("search.settings")
            Button {
                model.startSearch()
            } label: {
                Label("Run search", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.operation.isLoading)
            .keyboardShortcut("r", modifiers: .command)
            .help("Run a manual job search")
            .accessibilityIdentifier("search.run")
        }
        .padding(16)
    }

    private var filterBar: some View {
        HStack(spacing: 12) {
            TextField("Filter title, company, or location", text: $model.filters.query)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 240, idealWidth: 340)
                .accessibilityIdentifier("search.filter.query")
            Picker("Status", selection: $model.filters.status) {
                Text("All statuses").tag(JobStatus?.none)
                ForEach(JobStatus.allCases, id: \.self) { status in
                    Text(status.rawValue).tag(Optional(status))
                }
            }
            .frame(width: 155)
            .accessibilityIdentifier("search.filter.status")
            HStack(spacing: 6) {
                Text("Fit ≥")
                    .foregroundStyle(.secondary)
                Slider(value: fitBinding, in: 0...100, step: 5)
                    .frame(width: 110)
                Text("\(model.filters.minimumFit)")
                    .monospacedDigit()
                    .frame(width: 26, alignment: .trailing)
            }
            Toggle(isOn: $model.filters.favoritesOnly) {
                Label("Favorites", systemImage: "star.fill")
            }
            .toggleStyle(.button)
            .help("Show favorites only")
            .accessibilityIdentifier("search.filter.favorites")
            Spacer()
            Text("\(model.filteredListings.count) result\(model.filteredListings.count == 1 ? "" : "s")")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private var fitBinding: Binding<Double> {
        Binding(
            get: { Double(model.filters.minimumFit) },
            set: { model.filters.minimumFit = Int($0) }
        )
    }

    private var resultsPane: some View {
        VStack(spacing: 0) {
            if model.filteredListings.isEmpty {
                EmptyPaneView(
                    title: "No matching jobs",
                    systemImage: "line.3.horizontal.decrease.circle",
                    description: "Adjust the filters or run a new search."
                )
            } else {
                Table(model.filteredListings, selection: $model.selection) {
                    TableColumn("") { listing in
                        Image(systemName: listing.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(listing.isFavorite ? Color.yellow : Color.secondary)
                            .accessibilityLabel(listing.isFavorite ? "Favorite" : "Not favorite")
                    }
                    .width(24)
                    TableColumn("Role") { listing in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(listing.title)
                                .fontWeight(.medium)
                            Text(listing.company)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .width(min: 170, ideal: 230)
                    TableColumn("Location", value: \.location)
                        .width(min: 115, ideal: 150)
                    TableColumn("Fit") { listing in
                        ScoreBadge(score: listing.fitScore)
                    }
                    .width(60)
                    TableColumn("Status") { listing in
                        Text(listing.status.rawValue)
                            .foregroundStyle(listing.status == .archived ? .secondary : .primary)
                    }
                    .width(90)
                    TableColumn("Published") { listing in
                        Text(listing.publishedAt, style: .relative)
                            .foregroundStyle(.secondary)
                    }
                    .width(90)
                }
                .contextMenu(forSelectionType: JobListing.ID.self) { _ in
                    Button("Toggle favorite") { model.toggleFavorite() }
                    Menu("Set status") {
                        ForEach(JobStatus.allCases, id: \.self) { status in
                            Button(status.rawValue) { model.updateStatus(status) }
                        }
                    }
                    Divider()
                    Button("Archive", role: .destructive) { model.archiveSelected() }
                } primaryAction: { _ in
                    guard model.selectedListing != nil else { return }
                    Task {
                        if let job = model.selectedListing {
                            await applications.prepare(job: job, documents: profile.documents)
                            model.showsPreparation = true
                        }
                    }
                }
                .accessibilityIdentifier("search.resultsTable")
            }
        }
    }

    @ViewBuilder
    private var detailsPane: some View {
        if let listing = model.selectedListing {
            JobDetailView(
                listing: listing,
                onFavorite: model.toggleFavorite,
                onStatus: model.updateStatus,
                onNotes: model.updateNotes,
                onPrepare: {
                    Task {
                        await applications.prepare(job: listing, documents: profile.documents)
                        model.showsPreparation = true
                    }
                }
            )
        } else {
            EmptyPaneView(
                title: "Select a job",
                systemImage: "briefcase",
                description: "Choose a result to review its fit and requirements."
            )
        }
    }
}

private struct JobDetailView: View {
    let listing: JobListing
    let onFavorite: () -> Void
    let onStatus: (JobStatus) -> Void
    let onNotes: (String) -> Void
    let onPrepare: () -> Void
    @State private var notes: String

    init(
        listing: JobListing,
        onFavorite: @escaping () -> Void,
        onStatus: @escaping (JobStatus) -> Void,
        onNotes: @escaping (String) -> Void,
        onPrepare: @escaping () -> Void
    ) {
        self.listing = listing
        self.onFavorite = onFavorite
        self.onStatus = onStatus
        self.onNotes = onNotes
        self.onPrepare = onPrepare
        _notes = State(initialValue: listing.notes)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(listing.title)
                                .font(.title2.weight(.semibold))
                            Text("\(listing.company) · \(listing.location)")
                                .foregroundStyle(.secondary)
                            Text(
                                "\(listing.source) · \(listing.publishedAt.formatted(.relative(presentation: .named)))"
                            )
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        ScoreBadge(score: listing.fitScore)
                    }

                    Text(listing.summary)
                        .lineSpacing(3)

                    if listing.dimensions.contains(where: \.isDealBreaker) {
                        InlineBanner(
                            message: "A confirmed hard conflict caps this fit score at 25.",
                            systemImage: "exclamationmark.octagon.fill",
                            tint: .red
                        )
                    }

                    GroupBox("Fit breakdown") {
                        VStack(spacing: 0) {
                            ForEach(listing.dimensions) { dimension in
                                FitDimensionRow(dimension: dimension)
                                if dimension.id != listing.dimensions.last?.id { Divider() }
                            }
                        }
                    }

                    GroupBox("Application requirements") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(listing.requirements) { requirement in
                                Label {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(requirement.title)
                                        Text(requirement.detail)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: requirement.isSatisfied ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(requirement.isSatisfied ? .green : .secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notes")
                            .font(.headline)
                        TextEditor(text: $notes)
                            .font(.body)
                            .frame(minHeight: 90)
                            .padding(5)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            .onChange(of: notes) { _, value in onNotes(value) }
                            .accessibilityIdentifier("job.notes")
                    }
                }
                .padding(18)
            }
            Divider()
            HStack {
                Button(action: onFavorite) {
                    Label(
                        listing.isFavorite ? "Favorited" : "Favorite",
                        systemImage: listing.isFavorite ? "star.fill" : "star")
                }
                .help("Toggle favorite")
                Menu {
                    ForEach(JobStatus.allCases, id: \.self) { status in
                        Button(status.rawValue) { onStatus(status) }
                    }
                } label: {
                    Label(listing.status.rawValue, systemImage: "flag")
                }
                Spacer()
                Button(action: onPrepare) {
                    Label("Prepare Files", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .help("Review and build an application package")
                .accessibilityIdentifier("job.prepare")
            }
            .padding(12)
        }
        .id(listing.id)
        .accessibilityIdentifier("job.detail")
    }
}

private struct FitDimensionRow: View {
    let dimension: FitDimension

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(dimension.name)
                    .fontWeight(.medium)
                Text("\(dimension.weight)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let score = dimension.score {
                    Text("\(score)")
                        .monospacedDigit()
                        .foregroundStyle(dimension.isDealBreaker ? .red : .primary)
                } else {
                    Text("Unknown")
                        .foregroundStyle(.secondary)
                }
            }
            Text(dimension.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

private struct SearchSettingsView: View {
    @Bindable var model: JobSearchViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newSourceName = ""
    @State private var newSourceAddress = "https://"

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Search settings", subtitle: "Only enabled public HTTPS sources are searched") {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            Form {
                Section("Search plan") {
                    TextField("Role or search phrase", text: $model.filters.query)
                    LabeledContent(
                        "Generated plan",
                        value: model.filters.query.isEmpty
                            ? "Use profile preferences and enabled sources"
                            : "Search for “\(model.filters.query)” across enabled sources"
                    )
                    .foregroundStyle(.secondary)
                }
                Section("Sources") {
                    ForEach($model.sources) { $source in
                        HStack {
                            Toggle(isOn: $source.isEnabled) {
                                VStack(alignment: .leading) {
                                    Text(source.name)
                                    Text(source.address)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                model.sources.removeAll { $0.id == source.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove source")
                        }
                    }
                    HStack {
                        TextField("Name", text: $newSourceName)
                        TextField("https://careers.example.com", text: $newSourceAddress)
                        Button("Add") {
                            guard !newSourceName.trimmingCharacters(in: .whitespaces).isEmpty,
                                newSourceAddress.lowercased().hasPrefix("https://")
                            else { return }
                            model.sources.append(SearchSource(name: newSourceName, address: newSourceAddress))
                            newSourceName = ""
                            newSourceAddress = "https://"
                        }
                        .disabled(
                            newSourceName.trimmingCharacters(in: .whitespaces).isEmpty
                                || !newSourceAddress.lowercased().hasPrefix("https://")
                        )
                        .accessibilityIdentifier("search.source.add")
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 680, height: 520)
    }
}

private struct SearchRunHistoryView: View {
    @Bindable var model: JobSearchViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(
                title: "Search run history", subtitle: "Partial results remain available after warnings or cancellation"
            ) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            Table(model.runs) {
                TableColumn("Started") { run in
                    Text(run.startedAt.formatted(date: .abbreviated, time: .shortened))
                }
                TableColumn("State", value: \.state)
                TableColumn("Found") { run in Text("\(run.foundCount)") }
                TableColumn("Analyzed") { run in Text("\(run.analyzedCount)") }
                TableColumn("Warnings") { run in Text("\(run.warningCount)") }
            }
            if !model.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Latest warnings")
                        .font(.headline)
                    ForEach(model.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.08))
            }
        }
        .frame(minWidth: 720, minHeight: 480)
    }
}
