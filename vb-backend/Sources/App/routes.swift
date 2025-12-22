import Vapor

public func routes(_ app: Application) throws {
    let api = app.grouped("api")

    // публичные
    try api.register(collection: AuthController())
    try api.register(collection: MediaController())
    try api.register(collection: AuthCallSessionsController())

    // авторизованные (требуют токен)
    let authed = api.grouped(UserTokenAuthMiddleware())

    try authed.register(collection: MeController())
    try authed.register(collection: ServicesController())
    try authed.register(collection: MastersController())
    try authed.register(collection: BookingsController())
    try authed.register(collection: CarsController())
    try authed.register(collection: GarageController())
    try authed.register(collection: PostsController())
    try authed.register(collection: ReviewsController())

    // ✅ календарь мастеров (админские операции внутри)
    try authed.register(collection: MasterSchedulesController())

    app.get { _ async in "VB backend is running" }
}
