import Vapor
import Fluent

struct ReviewsController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let reviews = routes.grouped("reviews")

        // ✅ НОВОЕ: список отзывов
        reviews.get(use: listReviews)

        // было
        reviews.post(use: createReview)
        reviews.post(":id", "approve", use: approveReview)
        reviews.delete(":id", use: deleteReview)
    }

    // MARK: - GET /api/reviews
    //
    // По умолчанию отдаём ВСЕ отзывы.
    // Если хочешь отдавать только одобренные для публичного экрана — включи фильтр ниже.
    //
    // Можно также сделать режим через query:
    // /api/reviews?approved=true
    //
    func listReviews(req: Request) async throws -> [Review] {
        let approvedOnly = (req.query[Bool.self, at: "approved"] ?? false)

        var q = Review.query(on: req.db)
            .sort(\.$createdAt, .descending)

        if approvedOnly {
            q = q.filter(\.$isApproved == true)
        }

        return try await q.all()
    }

    // MARK: - POST /api/reviews

    struct CreateReviewInput: Content {
        let bookingId: UUID
        let text: String
        let createdAt: Date
        let carBrand: String?
        let carModel: String?
        let imageURL: String?
    }

    func createReview(req: Request) async throws -> Review {
        let input = try req.content.decode(CreateReviewInput.self)

        // Проверяем, что booking существует
        guard let _ = try await Booking.find(input.bookingId, on: req.db) else {
            throw Abort(.badRequest, reason: "Booking not found")
        }

        let review = Review(
            bookingID: input.bookingId,
            text: input.text,
            createdAt: input.createdAt,
            carBrand: input.carBrand,
            carModel: input.carModel,
            imageURL: input.imageURL,
            isApproved: false
        )

        try await review.save(on: req.db)
        return review
    }

    // MARK: - POST /api/reviews/:id/approve

    func approveReview(req: Request) async throws -> Review {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let review = try await Review.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        review.isApproved = true
        try await review.save(on: req.db)
        return review
    }

    // MARK: - DELETE /api/reviews/:id

    func deleteReview(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let review = try await Review.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        try await review.delete(on: req.db)
        return .noContent
    }
}
