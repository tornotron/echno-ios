import Foundation

/// Reads the vendored OpenAPI document so tests can assert against the contract
/// itself, not just against generated Swift.
///
/// The generated code cannot answer "which HTTP path does this operation hit?" —
/// that lives only in the document. The backend renames operations, and a
/// rename changes nothing on the wire, so that question needs asking directly
/// or a regeneration could quietly point the app at a different controller
/// family — or leave a token exemption naming an operation that is gone.
enum OpenAPIDocumentFixture {

    struct Document {
        private let operationPaths: [String: String]
        private let operationDescriptions: [String: String]
        private let schemas: [String: [String: Any]]

        init(
            operationPaths: [String: String],
            operationDescriptions: [String: String] = [:],
            schemas: [String: [String: Any]] = [:]
        ) {
            self.operationPaths = operationPaths
            self.operationDescriptions = operationDescriptions
            self.schemas = schemas
        }

        func path(forOperation id: String) -> String? { operationPaths[id] }

        /// What the backend says the operation does, where twins that share a
        /// path shape differ in behaviour the schema cannot show.
        func description(forOperation id: String) -> String? { operationDescriptions[id] }

        /// The values a schema's string property is limited to, for an enum
        /// the app reads leniently and must still know in full.
        func enumValues(ofProperty property: String, inSchema schema: String) -> [String]? {
            let properties = schemas[schema]?["properties"] as? [String: [String: Any]]
            return properties?[property]?["enum"] as? [String]
        }
    }

    /// Walks up from this file to the repository root, so the test does not
    /// depend on the working directory `swift test` happens to run in.
    static func load(file: StaticString = #filePath) throws -> Document {
        var directory = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        while directory.path != "/" {
            let candidate =
                directory
                .appending(path: "Sources/EchnoAPI/openapi.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try parse(candidate)
            }
            directory.deleteLastPathComponent()
        }
        throw FixtureError.documentNotFound
    }

    private static func parse(_ url: URL) throws -> Document {
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        guard
            let root = raw as? [String: Any],
            let paths = root["paths"] as? [String: [String: Any]]
        else { throw FixtureError.malformed }

        var operationPaths: [String: String] = [:]
        var operationDescriptions: [String: String] = [:]
        for (path, methods) in paths {
            for (method, operation) in methods {
                guard ["get", "post", "put", "patch", "delete"].contains(method),
                    let operation = operation as? [String: Any],
                    let id = operation["operationId"] as? String
                else { continue }
                operationPaths[id] = path
                operationDescriptions[id] = operation["description"] as? String
            }
        }
        let components = root["components"] as? [String: Any]
        let schemas = components?["schemas"] as? [String: [String: Any]] ?? [:]
        return Document(operationPaths: operationPaths, operationDescriptions: operationDescriptions, schemas: schemas)
    }

    enum FixtureError: Error { case documentNotFound, malformed }
}
