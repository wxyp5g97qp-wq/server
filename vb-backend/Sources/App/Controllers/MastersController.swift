import Vapor
import Fluent

struct MastersController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let masters = routes.grouped("masters")
        masters.get(use: list)
        masters.post(use: create)
        masters.put(":id", use: update)
        masters.delete(":id", use: delete)
    }

    struct MasterInput: Content {
        let name: String
        let categories: [String]
        let imageURL: String?
    }

    func list(req: Request) async throws -> [AdminMaster] {
        try await AdminMaster.query(on: req.db).all()
    }

    func create(req: Request) async throws -> AdminMaster {
        let input = try req.content.decode(MasterInput.self)

        let m = AdminMaster(
            name: input.name,
            categories: input.categories,
            imageURL: input.imageURL          // <- ВАЖНО
        )

        try await m.save(on: req.db)
        return m
    }

    func update(req: Request) async throws -> AdminMaster {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Missing master id")
        }

        let input = try req.content.decode(MasterInput.self)

        guard let m = try await AdminMaster.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        m.name = input.name
        m.categories = input.categories
        m.imageURL = input.imageURL          // <- ВАЖНО

        try await m.save(on: req.db)
        return m
    }

    func delete(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Missing master id")
        }
        guard let m = try await AdminMaster.find(id, on: req.db) else {
            throw Abort(.notFound)
        }
        try await m.delete(on: req.db)
        return .noContent
    }
}
