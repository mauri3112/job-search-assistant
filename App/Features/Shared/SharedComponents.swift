import SwiftUI

struct OperationStatusView: View {
    let state: LoadableState
    var onCancel: (() -> Void)?

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case let .loading(stage, progress):
            HStack(spacing: 10) {
                ProgressView(value: progress)
                    .frame(width: 120)
                    .accessibilityLabel(stage)
                    .accessibilityValue(Text(progress, format: .percent))
                Text(stage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let onCancel {
                    Button("Cancel", role: .cancel, action: onCancel)
                        .buttonStyle(.borderless)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("operation.cancel")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        case let .failed(message):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.callout)
                Spacer()
            }
            .padding(10)
            .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("operation.error")
        }
    }
}

struct InlineBanner: View {
    let message: String
    var systemImage = "checkmark.circle.fill"
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
            Text(message)
                .font(.callout)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("inline.banner")
    }
}

struct PaneHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: () -> Trailing

    init(title: String, subtitle: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct ScoreBadge: View {
    let score: Int

    private var tint: Color {
        switch score {
        case 80...: .green
        case 60...: .orange
        default: .red
        }
    }

    var body: some View {
        Text("\(score)")
            .font(.system(.body, design: .rounded, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.12), in: Capsule())
            .accessibilityLabel("Fit score")
            .accessibilityValue("\(score) out of 100")
    }
}

struct EmptyPaneView: View {
    let title: String
    let systemImage: String
    let description: String

    var body: some View {
        ContentUnavailableView(
            title,
            systemImage: systemImage,
            description: Text(description)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
