import Vapor
import Fluent

struct CarsController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let cars = routes.grouped("cars")
        cars.get(use: listMyCars)
        cars.post(use: createCar)
        cars.put(":id", use: updateCar)
        cars.delete(":id", use: deleteCar)
    }

    // MARK: - DTO

    struct CarInput: Content {
        let plate: String
        let brand: String
        let model: String
        let year: Int?
        let bodyType: String?
    }

    // MARK: - GET /api/cars

    func listMyCars(req: Request) async throws -> [Car] {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()

        return try await Car.query(on: req.db)
            .filter(\.$user.$id == userID)
            .sort(\.$createdAt, .descending)
            .all()
    }

    // MARK: - POST /api/cars

    func createCar(req: Request) async throws -> Car {
        let user = try req.auth.require(User.self)
        let userID = try user.requireID()
        let input = try req.content.decode(CarInput.self)

        let plate = normalizePlate(input.plate)
        guard !plate.isEmpty else {
            throw Abort(.badRequest, reason: "Plate is required")
        }

        // защита от дублей
        if let _ = try await Car.query(on: req.db)
            .filter(\.$user.$id == userID)
            .filter(\.$plate == plate)
            .first()
        {
            throw Abort(.conflict, reason: "Car already exists")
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

    // MARK: - PUT /api/cars/:id

    func updateCar(req: Request) async throws -> Car {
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
        let plate = normalizePlate(input.plate)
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

    // MARK: - DELETE /api/cars/:id

    func deleteCar(req: Request) async throws -> HTTPStatus {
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

    // MARK: - Helpers

    private func normalizePlate(_ s: String) -> String {
        s.uppercased().filter {
            $0.isNumber ||
            ($0 >= "A" && $0 <= "Z") ||
            ($0 >= "А" && $0 <= "Я")
        }
    }
}
