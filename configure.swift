import Vapor
import Fluent
import FluentSQLiteDriver

public func configure(_ app: Application) throws {
    app.http.server.configuration.hostname = "0.0.0.0"
    app.http.server.configuration.port = 8080
    // MARK: - Database (SQLite file)
    app.databases.use(.sqlite(.file("vbunker.sqlite")), as: .sqlite)
    
    app.middleware.use(FileMiddleware(publicDirectory: app.directory.publicDirectory))

    app.routes.defaultMaxBodySize = "25mb"

    // MARK: - Migrations
    app.migrations.add(CreateUser())
    app.migrations.add(CreateServiceCategory())
    app.migrations.add(CreateServiceItem())
    app.migrations.add(CreateAdminMaster())
    app.migrations.add(CreateBooking())
    app.migrations.add(CreatePost())
    app.migrations.add(CreateReview())

    // Автоматически прогоняем миграции при старте (удобно для разработки)
    try app.autoMigrate().wait()

    // MARK: - Routes
    try routes(app)
}
