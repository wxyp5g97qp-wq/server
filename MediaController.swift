import Vapor

struct MediaController: RouteCollection {

    func boot(routes: RoutesBuilder) throws {
        let media = routes.grouped("media")
        media.post("upload", use: upload)
    }

    struct UploadResponse: Content {
        let url: String
    }

    func upload(req: Request) async throws -> UploadResponse {
        struct Input: Content {
            var file: File
        }

        let input = try req.content.decode(Input.self)

        // Папка Public/media
        let mediaDir = req.application.directory.publicDirectory + "media/"
        try FileManager.default.createDirectory(atPath: mediaDir, withIntermediateDirectories: true)

        let ext = URL(fileURLWithPath: input.file.filename).pathExtension
        let name = UUID().uuidString + (ext.isEmpty ? "" : ".\(ext)")
        let path = mediaDir + name

        // ByteBuffer -> Data
        let data = Data(buffer: input.file.data)

        // Записываем файл
        try await req.fileio.writeFile(.init(data: data), at: path)

        // URL будет доступен как http://<host>:<port>/media/<name>
        return UploadResponse(url: "/media/\(name)")
    }
}