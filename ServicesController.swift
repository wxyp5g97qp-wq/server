import Vapor
import Fluent

struct ServicesController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let services = routes.grouped("services")
        services.get("catalog", use: catalog)
        services.post(use: create)
        services.put(":id", use: update)
        services.delete(":id", use: delete)
    }

    struct ServiceCreateInput: Content {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    struct ServiceUpdateInput: Content {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    func catalog(req: Request) async throws -> [ServiceCategoryResponse] {
        let cats = try await ServiceCategory.query(on: req.db)
            .with(\.$services)
            .all()

        return cats.map { cat in
            ServiceCategoryResponse(
                id: cat.id,
                title: cat.title,
                services: cat.services.map { $0.toResponse() }
            )
        }
    }

    func create(req: Request) async throws -> ServiceItemResponse {
        let input = try req.content.decode(ServiceCreateInput.self)

        // найти/создать категорию по title
        let category: ServiceCategory
        if let existing = try await ServiceCategory.query(on: req.db)
            .filter(\.$title == input.categoryTitle)
            .first() {
            category = existing
        } else {
            let new = ServiceCategory(title: input.categoryTitle)
            try await new.save(on: req.db)
            category = new
        }

        let categoryID = try category.requireID()

        let item = ServiceItem(
            categoryID: categoryID,
            title: input.title,
            area: input.area,
            durationMinutes: input.durationMinutes,
            priceRubles: input.priceRubles,
            imageURL: input.imageURL           // <- ВАЖНО: сохраняем
        )

        try await item.save(on: req.db)
        return item.toResponse()
    }

    func update(req: Request) async throws -> ServiceItemResponse {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Missing service id")
        }

        let input = try req.content.decode(ServiceUpdateInput.self)

        guard let item = try await ServiceItem.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        // категория
        let category: ServiceCategory
        if let existing = try await ServiceCategory.query(on: req.db)
            .filter(\.$title == input.categoryTitle)
            .first() {
            category = existing
        } else {
            let new = ServiceCategory(title: input.categoryTitle)
            try await new.save(on: req.db)
            category = new
        }
        item.$category.id = try category.requireID()

        item.title = input.title
        item.area = input.area
        item.durationMinutes = input.durationMinutes
        item.priceRubles = input.priceRubles
        item.imageURL = input.imageURL        // <- ВАЖНО: сохраняем

        try await item.save(on: req.db)
        return item.toResponse()
    }

    func delete(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Missing service id")
        }
        guard let item = try await ServiceItem.find(id, on: req.db) else {
            throw Abort(.notFound)
        }
        try await item.delete(on: req.db)
        return .noContent
    }
}
