import Vapor
import Fluent

struct PostsController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let posts = routes.grouped("posts")

        posts.get("news", use: listNews)
        posts.get("promo", use: listPromo)

        posts.post("news", use: createNews)
        posts.post("promo", use: createPromo)

        posts.delete(":id", use: deletePost)
    }

    // MARK: - GET

    // GET /api/posts/news
    func listNews(req: Request) async throws -> [Post] {
        try await Post.query(on: req.db)
            .filter(\.$type == .news)
            .sort(\.$id, .descending)
            .all()
    }

    // GET /api/posts/promo
    func listPromo(req: Request) async throws -> [Post] {
        try await Post.query(on: req.db)
            .filter(\.$type == .promo)
            .sort(\.$id, .descending)
            .all()
    }

    // MARK: - POST

    struct CreatePostInput: Content {
        let authorName: String
        let carName: String?
        let text: String
        let dateString: String
        let imageURLs: [String]
    }

    // POST /api/posts/news
    func createNews(req: Request) async throws -> Post {
        let input = try req.content.decode(CreatePostInput.self)
        let carName = input.carName ?? "Работа"

        let post = Post(
            type: .news,
            authorName: input.authorName,
            carName: carName,
            dateString: input.dateString,
            text: input.text,
            imageURLs: input.imageURLs
        )

        try await post.save(on: req.db)
        return post
    }

    // POST /api/posts/promo
    func createPromo(req: Request) async throws -> Post {
        let input = try req.content.decode(CreatePostInput.self)

        let post = Post(
            type: .promo,
            authorName: input.authorName,
            carName: "Акция",
            dateString: input.dateString,
            text: input.text,
            imageURLs: input.imageURLs
        )

        try await post.save(on: req.db)
        return post
    }

    // MARK: - DELETE

    // DELETE /api/posts/:id
    func deletePost(req: Request) async throws -> HTTPStatus {
        guard let id = req.parameters.get("id", as: UUID.self) else {
            throw Abort(.badRequest)
        }

        guard let post = try await Post.find(id, on: req.db) else {
            throw Abort(.notFound)
        }

        try await post.delete(on: req.db)
        return .noContent
    }
}
