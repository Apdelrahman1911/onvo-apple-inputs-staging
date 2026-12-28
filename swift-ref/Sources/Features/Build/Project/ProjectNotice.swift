import Foundation

extension ToastCenter {
    /// Says that work on a project is finished.
    func show(_ notice: ProjectModel.Notice) {
        switch notice {
        case .saved: success(tr("studio.edit.saved"))
        case .linkLive(let version): success(tr("studio.link.done", ["version": version]))
        case .linkRemoved: success(tr("studio.link.removed"))
        case .inReview: info(tr("ui.status.inReview"))
        case .approved: success(tr("studio.store.result.approved"))
        case .changesRequested: info(tr("studio.store.result.changes"))
        case .published(let version): success(tr("studio.store.done", ["version": version]))
        case .publishedUnheard: info(tr("studio.store.done.unreached"))
        case .removed: success(tr("studio.store.removed"))
        case .versionArrived(let version): success(tr("studio.build.arrived", ["version": version]))
        case .versionMade(let version): success(tr("studio.build.arrived", ["version": version]))
        case .upToDate: info(tr("studio.build.upToDate"))
        }
    }
}
