import Foundation
import JavaScriptCore

public enum ScriptOptimizationError: LocalizedError {
    case unsupportedLanguage, unavailable, failed(String)
    public var errorDescription: String? {
        switch self {
        case .unsupportedLanguage: "Local text optimization supports English and Spanish."
        case .unavailable: "The bundled local text optimizer could not be loaded."
        case .failed(let detail): "Local text optimization failed: \(detail)"
        }
    }
}

public struct PronunciationEntry: Codable, Sendable {
    public let from: String
    public let to: String
    public let mode: String
    public init(from: String, to: String, mode: String = "word") {
        self.from = from; self.to = to; self.mode = mode
    }
}

public struct ScriptOptimizationResult: Codable, Sendable {
    public let text: String
    public let warnings: [String]
    public var report: String {
        let summary = "Prepared locally using English/Spanish rules and the bundled pronunciation dictionary. No language model was used."
        return summary + (warnings.isEmpty ? "\n\nNo unconverted items were detected." : "\n\nReview these unconverted items:\n" + warnings.map { "• \($0)" }.joined(separator: "\n"))
    }
}

/// Runs the pinned, bundled scripts in an isolated JavaScriptCore context. No
/// network, Python installation, Node runtime, or dynamically downloaded code.
public enum ScriptTextOptimizer {
    public static func optimize(_ text: String, language: String,
                                pronunciations: [PronunciationEntry]? = nil) throws -> ScriptOptimizationResult {
        guard ["en", "es"].contains(language) else { throw ScriptOptimizationError.unsupportedLanguage }
        guard let context = JSContext() else { throw ScriptOptimizationError.unavailable }
        let names = ["optimize-common", "optimize-en", "optimize-es", "optimize"]
        context.evaluateScript("var ttsModules = Object.create(null); function require(name) { if (!ttsModules[name]) throw new Error('Unknown bundled module'); return ttsModules[name]; }")
        try check(context)
        for name in names {
            let source = try resource(name, extension: "js")
            // Only trusted bundle code is evaluated. Manuscript text is supplied
            // later as a JS function argument, never interpolated into code.
            let wrapped = "ttsModules['./\(name)'] = (function() { const module = {exports: {}}; const exports = module.exports;\n\(source)\nreturn module.exports; })();"
            context.evaluateScript(wrapped)
            try check(context)
        }
        let lexicon: Any
        if let pronunciations {
            lexicon = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pronunciations))
        } else {
            let seed = try JSONSerialization.jsonObject(with: Data(try resource("pronunciations.seed", extension: "json").utf8)) as? [String: Any]
            guard let entries = seed?[language] as? [[String: Any]] else { throw ScriptOptimizationError.unavailable }
            lexicon = entries
        }
        guard let function = context.evaluateScript("ttsModules['./optimize'].optimize"), !function.isUndefined,
              let value = function.call(withArguments: [text, language, lexicon]) else {
            try check(context)
            throw ScriptOptimizationError.unavailable
        }
        try check(context)
        context.setObject(value, forKeyedSubscript: "ttsResult" as NSString)
        guard let json = context.evaluateScript("JSON.stringify(ttsResult)")?.toString(), let data = json.data(using: .utf8) else {
            throw ScriptOptimizationError.unavailable
        }
        try check(context)
        return try JSONDecoder().decode(ScriptOptimizationResult.self, from: data)
    }

    private static func resource(_ name: String, extension ext: String) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "TTSOptimizer") else {
            throw ScriptOptimizationError.unavailable
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
    private static func check(_ context: JSContext) throws {
        if let exception = context.exception { throw ScriptOptimizationError.failed(exception.toString() ?? "JavaScript error") }
    }
}
