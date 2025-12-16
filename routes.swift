import Vapor

public func routes(_ app: Application) throws {
    let api = app.grouped("api")

    try api.register(collection: AuthController())
    try api.register(collection: ServicesController())
    try api.register(collection: MastersController())
    try api.register(collection: BookingsController())
    try api.register(collection: PostsController())
    try api.register(collection: ReviewsController())
    try api.register(collection: MediaController())

    // Тестовый корневой маршрут
    app.get { req async in
        "VB backend is running"
    }
}
