import SwiftUI

/// The profile that can not be shown, and why.
struct ProfileMissing: View {
    enum Reason {
        case notFound
        case closed(Profile)
        case failed(APIError)

        init(_ error: APIError) { self = [404, 410].contains(error.httpStatus) ? .notFound : .failed(error) }
    }

    let reason: Reason
    let retry: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch reason {
        case .notFound:
            EmptyState(art: .search, title: tr("profile.notFound.title"), message: tr("profile.notFound.message")) { home }
        case .closed(let profile):
            EmptyState(art: .locked, title: tr("profile.unavailable.title", ["username": profile.username]),
                       message: tr("profile.unavailable.\(profile.status.rawValue)")) { home }
        case .failed where !NetworkStatus.shared.isOnline:
            EmptyState(art: .offline, title: tr("profile.offline.title"), message: tr("profile.offline.text")) { again }
        case .failed:
            EmptyState(art: .broken, title: tr("profile.error.title"), message: tr("error.hint")) { again }
        }
    }

    private var home: some View {
        OnvoButton(tr("profile.notFound.backTimeline"), kind: .secondary) { router.open(nil, in: .home) }
    }

    private var again: some View {
        OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, action: retry)
    }
}

/// Bio and buttons while the profile loads.
struct ProfileSkeleton: View {
    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            SkeletonLine(width: 230)
            HStack(spacing: OnvoSpacing.sm) {
                SkeletonBox(radius: 22).frame(height: 44)
                SkeletonBox(radius: 22).frame(height: 44)
            }
        }
        .skeleton()
    }
}

/// A closed profile, below its header.
struct ProfileClosed: View {
    let access: Profile.Access

    var body: some View {
        switch access {
        case .open: EmptyView()
        case .blocked: EmptyState(icon: .ban, title: tr("profile.blockedThreads"))
        case .locked(let requested): EmptyState(icon: .lock, title: tr(requested ? "privacy.pending" : "privacy.locked"))
        }
    }
}
