import Vapor
import Fluent

struct MastersController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let masters = routes.grouped("masters")

        masters.get(use: listMasters)
        masters.post(use: createMaster)
        masters.put(":id", use: updateMaster)
        masters.delete(":id", use: deleteMaster)
    }

    // GET /api/masters
    func listMasters(req: Request) async throws -> [AdminMaster] {
        try await AdminMaster.query(on: req.db).all()
    }

    struct MasterInput: Content {
        let name: String
        let categories: [String]
        let imageURL: String?
    }

    // POST /api/masters
    func createMaster(req: Request) async throws -> AdminMaster {
        let input = try req.content.decode(MasterInput.self)

        let master = AdminMaster(
            name: input.name,
            categories: input.categories,
            imageURL: input.imageURL
        )
        try await master.save(on: req.db)
        return master
    }

    // PUT /api/masters/:id
    func updateMaster(req: Request) async throws -> AdminMaster {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        let input = try req.content.decode(MasterInput.self)

        guard let master = try await AdminMaster.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        master.name = input.name
        master.categories = input.categories
        master.imageURL = input.imageURL

        try await master.save(on: req.db)
        return master
    }

    // DELETE /api/masters/:id
    func deleteMaster(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let master = try await AdminMaster.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        try await master.delete(on: req.db)
        return .noContent
    }
}
