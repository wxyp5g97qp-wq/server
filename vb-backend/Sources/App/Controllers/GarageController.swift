import Vapor
import Fluent

struct GarageController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let garage = routes.grouped("garage")
        garage.get(use: list)
        garage.post(use: create)
        garage.put(":id", use: update)
        garage.delete(":id", use: delete)
    }

    // MARK: - DTO

    struct CarInput: Content {
        let plate: String
        let brand: String
        let model: String
        let year: Int?
        let bodyType: String?
    }

    // MARK: - GET /api/garage

    func list(req: Request) async throws -> [Car] {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        return try await Car.query(on: req.db)
            .filter(\.$user.$id == userID)
            .sort(\.$createdAt, .descending)
            .all()
    }

    // MARK: - POST /api/garage

    func create(req: Request) async throws -> Car {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        let input = try req.content.decode(CarInput.self)
        let plate = input.plate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plate.isEmpty else {
            throw Abort(.badRequest, reason: "Plate is required")
        }

        let car = Car(
            userID: userID,
            plate: plate,
            brand: input.brand,
            model: input.model,
            year: input.year,
            bodyType: input.bodyType
        )

        try await car.save(on: req.db)
        return car
    }

    // MARK: - PUT /api/garage/:id

    func update(req: Request) async throws -> Car {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let car = try await Car.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        guard car.$user.id == userID else {
            throw Abort(.forbidden)
        }

        let input = try req.content.decode(CarInput.self)
        let plate = input.plate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plate.isEmpty else {
            throw Abort(.badRequest, reason: "Plate is required")
        }

        car.plate = plate
        car.brand = input.brand
        car.model = input.model
        car.year = input.year
        car.bodyType = input.bodyType

        try await car.save(on: req.db)
        return car
    }

    // MARK: - DELETE /api/garage/:id

    func delete(req: Request) async throws -> HTTPStatus {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let car = try await Car.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        guard car.$user.id == userID else {
            throw Abort(.forbidden)
        }

        try await car.delete(on: req.db)
        return .noContent
    }
}
