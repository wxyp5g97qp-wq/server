import Foundation

struct AdminMaster: Identifiable, Hashable {
    let id: UUID
    var name: String
    var categories: Set<String>
    var imageData: Data?
    var imageURL: String?

    init(
        id: UUID = UUID(),
        name: String,
        categories: Set<String> = [],
        imageData: Data? = nil,
        imageURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.categories = categories
        self.imageData = imageData
        self.imageURL = imageURL
    }
}
