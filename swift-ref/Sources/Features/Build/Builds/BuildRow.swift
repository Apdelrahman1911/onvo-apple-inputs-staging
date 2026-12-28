import SwiftUI

/// One version: number, where it is played, when it came and for how many it is.
struct BuildRow: View {
    let build: GameBuild
    let project: Project
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        HStack(spacing: OnvoSpacing.sm) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(tr("studio.build.version", ["version": build.version])).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                        if build.version == project.latest {
                            Text(tr("studio.build.latest")).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                        }
                    }
                    Text([StudioText.time(build.createdAt), StudioText.capacity(build.manifest)].compactMap { $0 }.joined(separator: " · "))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                BuildStateMark(state: project.state(of: build))
            }
            Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct BuildStateMark: View {
    let state: Project.VersionState

    var body: some View {
        Text(StudioText.state(state))
            .onvoLabelFont(.caption, weight: .semibold)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(surface, in: Capsule())
    }

    private var color: Color {
        switch state {
        case .storeAndLink, .store, .link, .approved: OnvoColor.accent
        case .inReview: OnvoColor.warning
        case .changesRequested: OnvoColor.danger
        case .isPrivate: OnvoColor.textSecondary
        }
    }

    private var surface: Color {
        switch state {
        case .storeAndLink, .store, .link, .approved: OnvoColor.accentSoft
        case .inReview: OnvoColor.warning.opacity(0.14)
        case .changesRequested: OnvoColor.dangerSoft
        case .isPrivate: OnvoColor.fill
        }
    }
}
