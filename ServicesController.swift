import Vapor
import Fluent

struct ServicesController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let services = routes.grouped("services")

        services.get("catalog", use: getCatalog)
        services.post(use: createService)
        services.put(":id", use: updateService)
        services.delete(":id", use: deleteService)
    }

    // GET /api/services/catalog
    func getCatalog(req: Request) async throws -> [ServiceCategoryResponse] {
        let categories = try await ServiceCategory
            .query(on: req.db)
            .with(\.$services)
            .all()

        return categories.map { cat in
            ServiceCategoryResponse(
                id: cat.id,
                title: cat.title,
                services: cat.services.map { $0.toResponse() }
            )
        }
    }

    struct ServiceCreateInput: Content {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    // POST /api/services
    func createService(req: Request) async throws -> ServiceItemResponse {
        let input = try req.content.decode(ServiceCreateInput.self)

        // Найти или создать категорию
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

        let item = ServiceItem(
            categoryID: try category.requireID(),
            title: input.title,
            area: input.area,
            durationMinutes: input.durationMinutes,
            priceRubles: input.priceRubles,
            imageURL: input.imageURL
        )

        try await item.save(on: req.db)
        return item.toResponse()
    }

    struct ServiceUpdateInput: Content {
        let categoryTitle: String
        let title: String
        let area: String
        let durationMinutes: Int
        let priceRubles: Int
        let imageURL: String?
    }

    // PUT /api/services/:id
    func updateService(req: Request) async throws -> ServiceItemResponse {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        let input = try req.content.decode(ServiceUpdateInput.self)

        guard let item = try await ServiceItem.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        // Категория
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
        item.imageURL = input.imageURL

        try await item.save(on: req.db)
        return item.toResponse()
    }

    // DELETE /api/services/:id
    func deleteService(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let item = try await ServiceItem.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        try await item.delete(on: req.db)
        return .noContent
    }
}
