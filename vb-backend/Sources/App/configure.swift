import Vapor
import Fluent
import FluentSQLiteDriver
import DotEnv

public func configure(_ app: Application) throws {
    try DotEnv.load()
    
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
    app.migrations.add(CreateMasterSchedule())
    app.migrations.add(CreateBooking())
    //app.migrations.add(AddUserIdToBookings())
    //app.migrations.add(AddCarIdToBookings())
    app.migrations.add(CreatePost())
    app.migrations.add(CreateReview())
    app.migrations.add(AddAvatarAndTokenToUser())
    app.migrations.add(AddImageURLToServicesAndMasters())
    app.migrations.add(CreateCar())
    app.migrations.add(CreateCallAuthSession())

   

    //app.migrations.add(AddCreatedAtToCars()) poka meshaet
    
    /Users/vladislavkalasnikov/vb-backend/Sources/App/configure.swift
    // Автоматически прогоняем миграции при старте (удобно для разработки)
    try app.autoMigrate().wait()

    // MARK: - Routes
    try routes(app)
}
