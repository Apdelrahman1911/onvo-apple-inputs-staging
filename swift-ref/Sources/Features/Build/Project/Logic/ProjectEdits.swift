import Foundation

/// Changes to one game that exist only on this phone, and what they are based on.
struct ProjectEdits: Codable, Sendable, Hashable, Identifiable {
    /// The game.
    let id: String

    /// The saved listing the edits belong to.
    private(set) var savedForm: ListingForm
    private(set) var savedImages: [String]
    /// `expected_update`.
    private(set) var savedAt: String

    var form: ListingForm
    var artwork: [Artwork]

    init(_ project: Project) {
        id = project.id
        savedForm = ListingForm(project.listing)
        savedImages = project.listing.images
        savedAt = project.updatedAt
        form = savedForm
        artwork = [Artwork](saved: savedImages)
    }

    var isArtworkChanged: Bool { !artwork.isSame(as: savedImages) }
    var hasChanges: Bool { form != savedForm || isArtworkChanged }

    /// Somebody else saved a listing with other content.
    func conflicts(with project: Project) -> Bool {
        hasChanges && (ListingForm(project.listing) != savedForm || project.listing.images != savedImages)
    }

    /// Puts the edits on top of what the server has now.
    mutating func move(to project: Project) {
        let newForm = ListingForm(project.listing)
        form = form.moved(from: savedForm, to: newForm)
        artwork = artwork.moved(from: savedImages, to: project.listing.images)
        savedForm = newForm
        savedImages = project.listing.images
        savedAt = project.updatedAt
    }

    mutating func forgetUploads() {
        for index in artwork.indices { artwork[index].fileID = nil }
    }

    /// The server has exactly this.
    func isSaved(in project: Project, untitled: String) -> Bool {
        ListingBody.sent(ListingForm(project.listing)) == ListingBody(self, untitled: untitled).form
            && project.listing.images.count == artwork.count
            && zip(artwork, project.listing.images).allSatisfy { art, address in art.address.map { $0 == address } ?? true }
    }

    var pickedFiles: Set<String> {
        Set(artwork.compactMap { art in
            if case .picked(let file) = art.source { return file }
            return nil
        })
    }
}
