import Foundation

/// What a run of code text is, kept separate from any color so the theme decides how it looks.
enum CodeTokenKind: Sendable {
    case plain, keyword, type, string, comment, number, function
    /// Keys and attribute names: the left side of `key: value`, a CSS property, an XML attribute.
    case property
    /// A markup tag name.
    case tag
    case diffAdded, diffRemoved
}

struct CodeSpan: Sendable {
    let text: String
    let kind: CodeTokenKind
}

/// A structural rule matched at the start of a line. Capture group 1 is the part to color, which
/// is how the shape of a language gets highlighted when its keywords alone say almost nothing —
/// YAML being the clearest case, where the keys carry the meaning.
private struct LineRule {
    let pattern: String
    let kind: CodeTokenKind
}

/// Enough of a language's shape to tokenize it. This is deliberately not a parser: it only needs
/// to be right often enough to read well, and wrong in ways that stay local to one line.
private struct LanguageRules {
    var keywords: Set<String> = []
    var types: Set<String> = []
    var lineComments: [String] = []
    var blockComment: (open: String, close: String)?
    var quotes: [Character] = ["\"", "'"]
    var tripleQuotes = false
    /// Capitalized identifiers read as type names in most languages, but not in shell or config.
    var capitalizedMeansType = true
    var lineRules: [LineRule] = []
    /// `<tag attribute="value">`, where tag and attribute names are highlighted separately.
    var markup = false
    /// Whole lines colored by their leading + or -.
    var diff = false
    /// A quoted string followed by a colon is a key, not a value.
    var stringKeys = false
    var caseInsensitiveKeywords = false
}

private let cStyleComment = (open: "/*", close: "*/")

/// Compiled once and reused: a document can hold many code blocks, and rebuilding these per block
/// was the expensive part of the old highlighter. NSCache does its own locking, which is what
/// makes this safe to reach from the parsing task.
private final class RegexCache: @unchecked Sendable {
    static let shared = RegexCache()
    private let storage = NSCache<NSString, NSRegularExpression>()

    func regex(_ pattern: String) -> NSRegularExpression? {
        if let cached = storage.object(forKey: pattern as NSString) { return cached }
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        storage.setObject(regex, forKey: pattern as NSString)
        return regex
    }
}

private func cachedRegex(_ pattern: String) -> NSRegularExpression? {
    RegexCache.shared.regex(pattern)
}

// MARK: - Languages

private let keyValueRules = [
    LineRule(pattern: #"^\s*(?:-\s+)?([\w.\-/ ]+?)\s*:(?:\s|$)"#, kind: .property),
    LineRule(pattern: #"^\s*(\[[^\]]+\])"#, kind: .tag),
]

private func rules(for language: String) -> LanguageRules? {
    switch language.lowercased() {
    case "swift":
        LanguageRules(
            keywords: ["actor", "any", "as", "associatedtype", "async", "await", "break", "case", "catch", "class", "continue", "default", "defer", "deinit", "do", "else", "enum", "extension", "fallthrough", "false", "final", "for", "func", "guard", "if", "import", "in", "init", "inout", "internal", "is", "lazy", "let", "mutating", "nil", "nonisolated", "open", "operator", "private", "protocol", "public", "repeat", "return", "self", "Self", "some", "static", "struct", "subscript", "super", "switch", "throw", "throws", "true", "try", "typealias", "var", "weak", "where", "while"],
            types: ["Array", "Bool", "Character", "Data", "Dictionary", "Double", "Error", "Float", "Int", "Optional", "Result", "Set", "String", "URL", "UInt", "Void"],
            lineComments: ["//"], blockComment: cStyleComment, tripleQuotes: true)
    case "python", "py", "python3":
        LanguageRules(
            keywords: ["and", "as", "assert", "async", "await", "break", "class", "continue", "def", "del", "elif", "else", "except", "False", "finally", "for", "from", "global", "if", "import", "in", "is", "lambda", "None", "nonlocal", "not", "or", "pass", "raise", "return", "self", "True", "try", "while", "with", "yield"],
            types: ["bool", "bytes", "dict", "float", "int", "list", "object", "set", "str", "tuple"],
            lineComments: ["#"], tripleQuotes: true)
    case "javascript", "js", "jsx", "mjs", "cjs", "typescript", "ts", "tsx":
        LanguageRules(
            keywords: ["as", "async", "await", "break", "case", "catch", "class", "const", "continue", "debugger", "default", "delete", "do", "else", "export", "extends", "false", "finally", "for", "from", "function", "if", "implements", "import", "in", "instanceof", "interface", "let", "new", "null", "of", "return", "satisfies", "static", "super", "switch", "this", "throw", "true", "try", "type", "typeof", "undefined", "var", "void", "while", "yield"],
            types: ["Array", "Boolean", "Date", "Error", "JSON", "Map", "Math", "Number", "Object", "Promise", "RegExp", "Set", "String", "Symbol", "any", "boolean", "never", "number", "string", "unknown"],
            lineComments: ["//"], blockComment: cStyleComment, quotes: ["\"", "'", "`"])
    case "rust", "rs":
        LanguageRules(
            keywords: ["as", "async", "await", "break", "const", "continue", "crate", "dyn", "else", "enum", "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop", "match", "mod", "move", "mut", "pub", "ref", "return", "self", "Self", "static", "struct", "super", "trait", "true", "type", "unsafe", "use", "where", "while"],
            types: ["bool", "char", "f32", "f64", "i8", "i16", "i32", "i64", "isize", "Option", "Result", "String", "Vec", "u8", "u16", "u32", "u64", "usize"],
            lineComments: ["//"], blockComment: cStyleComment)
    case "go", "golang":
        LanguageRules(
            keywords: ["break", "case", "chan", "const", "continue", "default", "defer", "else", "fallthrough", "false", "for", "func", "go", "goto", "if", "import", "interface", "map", "nil", "package", "range", "return", "select", "struct", "switch", "true", "type", "var"],
            types: ["bool", "byte", "error", "float32", "float64", "int", "int32", "int64", "rune", "string", "uint"],
            lineComments: ["//"], blockComment: cStyleComment, quotes: ["\"", "'", "`"])
    case "java", "groovy", "gradle":
        LanguageRules(
            keywords: ["abstract", "assert", "boolean", "break", "case", "catch", "class", "const", "continue", "default", "def", "do", "else", "enum", "extends", "false", "final", "finally", "for", "if", "implements", "import", "instanceof", "interface", "native", "new", "null", "package", "private", "protected", "public", "return", "static", "super", "switch", "synchronized", "this", "throw", "throws", "transient", "true", "try", "void", "volatile", "while"],
            types: ["Boolean", "Double", "Float", "Integer", "List", "Long", "Map", "Object", "Set", "String", "double", "float", "int", "long"],
            lineComments: ["//"], blockComment: cStyleComment, tripleQuotes: true)
    case "kotlin", "kt", "kts":
        LanguageRules(
            keywords: ["as", "break", "by", "catch", "class", "companion", "const", "constructor", "continue", "crossinline", "data", "do", "else", "enum", "false", "finally", "for", "fun", "if", "import", "in", "infix", "init", "inline", "interface", "internal", "is", "lateinit", "null", "object", "open", "operator", "override", "package", "private", "protected", "public", "reified", "return", "sealed", "super", "suspend", "this", "throw", "true", "try", "typealias", "val", "var", "vararg", "when", "while"],
            types: ["Any", "Boolean", "Double", "Float", "Int", "List", "Long", "Map", "Set", "String", "Unit"],
            lineComments: ["//"], blockComment: cStyleComment, tripleQuotes: true)
    case "scala":
        LanguageRules(
            keywords: ["abstract", "case", "catch", "class", "def", "do", "else", "extends", "false", "final", "finally", "for", "forSome", "given", "if", "implicit", "import", "lazy", "match", "new", "null", "object", "override", "package", "private", "protected", "return", "sealed", "super", "this", "throw", "trait", "true", "try", "type", "val", "var", "while", "with", "yield"],
            types: ["Boolean", "Double", "Either", "Float", "Int", "List", "Long", "Map", "Option", "Seq", "Set", "String", "Unit"],
            lineComments: ["//"], blockComment: cStyleComment, tripleQuotes: true)
    case "c", "h":
        LanguageRules(
            keywords: ["auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else", "enum", "extern", "float", "for", "goto", "if", "include", "inline", "int", "long", "register", "return", "short", "signed", "sizeof", "static", "struct", "switch", "typedef", "union", "unsigned", "void", "volatile", "while"],
            types: ["FILE", "bool", "int8_t", "int16_t", "int32_t", "int64_t", "size_t", "ssize_t", "uint8_t", "uint16_t", "uint32_t", "uint64_t"],
            lineComments: ["//", "#"], blockComment: cStyleComment)
    case "cpp", "c++", "cc", "hpp", "hxx", "cxx":
        LanguageRules(
            keywords: ["auto", "break", "case", "catch", "class", "const", "constexpr", "continue", "default", "delete", "do", "else", "enum", "explicit", "export", "extern", "false", "for", "friend", "goto", "if", "include", "inline", "namespace", "new", "noexcept", "nullptr", "operator", "override", "private", "protected", "public", "return", "sizeof", "static", "struct", "switch", "template", "this", "throw", "true", "try", "typedef", "typename", "union", "using", "virtual", "void", "while"],
            types: ["bool", "char", "double", "float", "int", "long", "map", "shared_ptr", "size_t", "string", "unique_ptr", "unsigned", "vector"],
            lineComments: ["//", "#"], blockComment: cStyleComment)
    case "objc", "objective-c", "objectivec", "m", "mm":
        LanguageRules(
            keywords: ["BOOL", "break", "case", "const", "continue", "default", "do", "else", "enum", "extern", "for", "if", "implementation", "import", "include", "inline", "interface", "nil", "property", "protocol", "return", "self", "static", "struct", "super", "switch", "typedef", "void", "while", "YES", "NO"],
            types: ["NSArray", "NSDictionary", "NSError", "NSInteger", "NSNumber", "NSObject", "NSString", "NSURL", "id"],
            lineComments: ["//", "#"], blockComment: cStyleComment)
    case "csharp", "cs", "c#":
        LanguageRules(
            keywords: ["abstract", "as", "async", "await", "base", "bool", "break", "case", "catch", "checked", "class", "const", "continue", "default", "delegate", "do", "else", "enum", "event", "explicit", "extern", "false", "finally", "fixed", "for", "foreach", "get", "goto", "if", "implicit", "in", "interface", "internal", "is", "lock", "namespace", "new", "null", "object", "operator", "out", "override", "params", "private", "protected", "public", "readonly", "record", "ref", "return", "sealed", "set", "sizeof", "static", "struct", "switch", "this", "throw", "true", "try", "typeof", "using", "var", "virtual", "void", "while", "yield"],
            types: ["Console", "DateTime", "Dictionary", "Exception", "IEnumerable", "List", "Task", "bool", "byte", "char", "decimal", "double", "float", "int", "long", "string", "uint"],
            lineComments: ["//"], blockComment: cStyleComment)
    case "ruby", "rb", "gemfile", "rakefile":
        LanguageRules(
            keywords: ["alias", "and", "begin", "break", "case", "class", "def", "defined?", "do", "else", "elsif", "end", "ensure", "false", "for", "if", "in", "module", "next", "nil", "not", "or", "redo", "require", "require_relative", "rescue", "retry", "return", "self", "super", "then", "true", "unless", "until", "when", "while", "yield"],
            lineComments: ["#"])
    case "php":
        LanguageRules(
            keywords: ["abstract", "as", "break", "case", "catch", "class", "clone", "const", "continue", "declare", "default", "do", "echo", "else", "elseif", "extends", "false", "final", "finally", "fn", "for", "foreach", "function", "global", "if", "implements", "include", "instanceof", "interface", "namespace", "new", "null", "print", "private", "protected", "public", "require", "return", "static", "switch", "throw", "trait", "true", "try", "use", "var", "while"],
            lineComments: ["//", "#"], blockComment: cStyleComment)
    case "shell", "sh", "bash", "zsh", "console", "terminal", "shell-session", "shellsession":
        LanguageRules(
            keywords: ["case", "cd", "do", "done", "echo", "elif", "else", "esac", "exit", "export", "fi", "for", "function", "if", "in", "local", "read", "return", "set", "shift", "source", "then", "unset", "until", "while"],
            lineComments: ["#"], quotes: ["\"", "'", "`"], capitalizedMeansType: false)
    case "fish":
        LanguageRules(
            keywords: ["and", "begin", "case", "cd", "echo", "else", "end", "for", "function", "if", "in", "not", "or", "return", "set", "switch", "while"],
            lineComments: ["#"], capitalizedMeansType: false)
    case "powershell", "ps1", "pwsh":
        LanguageRules(
            keywords: ["begin", "break", "catch", "continue", "do", "else", "elseif", "end", "exit", "finally", "for", "foreach", "function", "if", "in", "param", "process", "return", "switch", "throw", "try", "until", "while"],
            lineComments: ["#"], blockComment: (open: "<#", close: "#>"), capitalizedMeansType: false)
    case "sql", "postgres", "postgresql", "mysql", "sqlite":
        LanguageRules(
            keywords: ["alter", "and", "as", "asc", "between", "by", "case", "cast", "column", "create", "cross", "default", "delete", "desc", "distinct", "drop", "else", "end", "exists", "foreign", "from", "full", "group", "having", "in", "index", "inner", "insert", "into", "is", "join", "key", "left", "like", "limit", "not", "null", "offset", "on", "or", "order", "outer", "primary", "references", "right", "select", "set", "table", "then", "union", "unique", "update", "using", "values", "view", "when", "where", "with"],
            types: ["bigint", "boolean", "date", "decimal", "float", "int", "integer", "jsonb", "numeric", "serial", "text", "timestamp", "uuid", "varchar"],
            lineComments: ["--"], blockComment: cStyleComment,
            capitalizedMeansType: false, caseInsensitiveKeywords: true)
    case "json", "jsonc", "json5":
        LanguageRules(keywords: ["false", "null", "true"],
                      lineComments: ["//"], capitalizedMeansType: false, stringKeys: true)
    case "yaml", "yml":
        LanguageRules(keywords: ["false", "no", "null", "off", "on", "true", "yes"],
                      lineComments: ["#"], capitalizedMeansType: false,
                      lineRules: keyValueRules, stringKeys: true)
    case "toml":
        LanguageRules(keywords: ["false", "true"], lineComments: ["#"], capitalizedMeansType: false,
                      lineRules: [LineRule(pattern: #"^\s*([\w.\-"]+)\s*="#, kind: .property),
                                  LineRule(pattern: #"^\s*(\[+[^\]]+\]+)"#, kind: .tag)])
    case "ini", "conf", "cfg", "properties", "env", "dotenv", "editorconfig":
        LanguageRules(keywords: ["false", "true"], lineComments: ["#", ";"], capitalizedMeansType: false,
                      lineRules: [LineRule(pattern: #"^\s*(?:export\s+)?([\w.\-]+)\s*="#, kind: .property),
                                  LineRule(pattern: #"^\s*(\[[^\]]+\])"#, kind: .tag)])
    case "css", "scss", "sass", "less":
        LanguageRules(
            keywords: ["and", "from", "important", "include", "media", "mixin", "not", "to", "use"],
            blockComment: cStyleComment, capitalizedMeansType: false,
            lineRules: [LineRule(pattern: #"^\s*([\w-]+)\s*:"#, kind: .property),
                        LineRule(pattern: #"^\s*([.#@:\[][^{};]*?)\s*\{"#, kind: .tag),
                        LineRule(pattern: #"^\s*([\w][\w\s.,#:\[\]()>-]*?)\s*\{"#, kind: .tag)])
    case "html", "xml", "svg", "vue", "xhtml", "svelte", "astro":
        LanguageRules(blockComment: (open: "<!--", close: "-->"),
                      capitalizedMeansType: false, markup: true)
    case "diff", "patch":
        LanguageRules(capitalizedMeansType: false, diff: true)
    case "dockerfile", "docker", "containerfile":
        LanguageRules(
            keywords: ["add", "arg", "cmd", "copy", "entrypoint", "env", "expose", "from", "healthcheck", "label", "onbuild", "run", "shell", "stopsignal", "user", "volume", "workdir", "as"],
            lineComments: ["#"], capitalizedMeansType: false, caseInsensitiveKeywords: true)
    case "makefile", "make", "mk", "justfile":
        LanguageRules(
            keywords: ["define", "else", "endef", "endif", "export", "ifdef", "ifeq", "ifndef", "ifneq", "include", "override", "unexport"],
            lineComments: ["#"], capitalizedMeansType: false,
            lineRules: [LineRule(pattern: #"^([\w.%/$()-]+)\s*:(?!=)"#, kind: .function),
                        LineRule(pattern: #"^([\w.-]+)\s*[:?+]?="#, kind: .property)])
    case "cmake":
        LanguageRules(
            keywords: ["else", "elseif", "endforeach", "endfunction", "endif", "endmacro", "foreach", "function", "if", "include", "macro", "not", "option", "project", "return", "set", "while"],
            lineComments: ["#"], capitalizedMeansType: false, caseInsensitiveKeywords: true)
    case "terraform", "hcl", "tf":
        LanguageRules(
            keywords: ["data", "false", "for", "for_each", "if", "in", "locals", "module", "null", "output", "provider", "resource", "terraform", "true", "variable"],
            lineComments: ["#", "//"], blockComment: cStyleComment, capitalizedMeansType: false,
            lineRules: [LineRule(pattern: #"^\s*([\w.\-]+)\s*="#, kind: .property)])
    case "graphql", "gql":
        LanguageRules(
            keywords: ["enum", "extend", "fragment", "implements", "input", "interface", "mutation", "on", "query", "scalar", "schema", "subscription", "type", "union"],
            types: ["Boolean", "Float", "ID", "Int", "String"], lineComments: ["#"])
    case "proto", "protobuf":
        LanguageRules(
            keywords: ["enum", "extend", "import", "map", "message", "oneof", "option", "optional", "package", "repeated", "required", "reserved", "returns", "rpc", "service", "syntax"],
            types: ["bool", "bytes", "double", "fixed32", "fixed64", "float", "int32", "int64", "string", "uint32", "uint64"],
            lineComments: ["//"], blockComment: cStyleComment)
    case "lua":
        LanguageRules(
            keywords: ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"],
            lineComments: ["--"], blockComment: (open: "--[[", close: "]]"))
    case "r":
        LanguageRules(
            keywords: ["break", "else", "for", "function", "if", "in", "library", "next", "repeat", "require", "return", "while", "TRUE", "FALSE", "NULL", "NA", "Inf"],
            lineComments: ["#"], capitalizedMeansType: false)
    case "perl", "pl", "pm":
        LanguageRules(
            keywords: ["and", "do", "else", "elsif", "eq", "for", "foreach", "if", "last", "local", "my", "ne", "next", "not", "or", "our", "package", "print", "require", "return", "sub", "unless", "until", "use", "while"],
            lineComments: ["#"], capitalizedMeansType: false)
    case "elixir", "ex", "exs":
        LanguageRules(
            keywords: ["alias", "case", "cond", "def", "defmodule", "defp", "defstruct", "do", "else", "end", "false", "fn", "for", "if", "import", "nil", "require", "rescue", "true", "unless", "use", "when", "with"],
            lineComments: ["#"], tripleQuotes: true)
    case "erlang", "erl":
        LanguageRules(
            keywords: ["after", "begin", "case", "catch", "end", "fun", "if", "module", "of", "receive", "try", "when"],
            lineComments: ["%"], capitalizedMeansType: false)
    case "haskell", "hs":
        LanguageRules(
            keywords: ["case", "class", "data", "deriving", "do", "else", "if", "import", "in", "instance", "let", "module", "newtype", "of", "then", "type", "where"],
            types: ["Bool", "Char", "Double", "Either", "Int", "IO", "Integer", "Maybe", "String"],
            lineComments: ["--"], blockComment: (open: "{-", close: "-}"))
    case "julia", "jl":
        LanguageRules(
            keywords: ["abstract", "begin", "break", "catch", "const", "continue", "do", "else", "elseif", "end", "export", "false", "finally", "for", "function", "global", "if", "import", "let", "local", "macro", "module", "mutable", "return", "struct", "true", "try", "using", "while"],
            lineComments: ["#"], tripleQuotes: true)
    case "dart":
        LanguageRules(
            keywords: ["abstract", "as", "assert", "async", "await", "break", "case", "catch", "class", "const", "continue", "default", "do", "dynamic", "else", "enum", "export", "extends", "extension", "external", "factory", "false", "final", "finally", "for", "get", "if", "implements", "import", "in", "is", "late", "library", "mixin", "new", "null", "on", "operator", "part", "required", "rethrow", "return", "set", "show", "static", "super", "switch", "this", "throw", "true", "try", "typedef", "var", "void", "while", "with", "yield"],
            types: ["List", "Map", "Set", "String", "Widget", "bool", "double", "int", "num"],
            lineComments: ["//"], blockComment: cStyleComment)
    case "zig":
        LanguageRules(
            keywords: ["align", "and", "anytype", "break", "catch", "comptime", "const", "continue", "defer", "else", "enum", "error", "export", "extern", "false", "fn", "for", "if", "inline", "null", "or", "orelse", "pub", "return", "struct", "switch", "test", "true", "try", "undefined", "union", "unreachable", "usingnamespace", "var", "while"],
            types: ["bool", "f32", "f64", "i8", "i32", "i64", "isize", "u8", "u32", "u64", "usize", "void"],
            lineComments: ["//"])
    case "nix":
        LanguageRules(
            keywords: ["assert", "else", "false", "if", "in", "inherit", "let", "or", "rec", "then", "true", "with"],
            lineComments: ["#"], blockComment: (open: "/*", close: "*/"), capitalizedMeansType: false)
    case "clojure", "clj", "cljs", "edn", "lisp", "scheme":
        LanguageRules(
            keywords: ["cond", "def", "defmacro", "defn", "do", "false", "fn", "if", "let", "loop", "nil", "ns", "recur", "require", "true", "when"],
            lineComments: [";"], capitalizedMeansType: false)
    case "ocaml", "ml":
        LanguageRules(
            keywords: ["and", "begin", "class", "do", "done", "else", "end", "exception", "false", "for", "fun", "function", "if", "in", "let", "match", "module", "mutable", "of", "open", "rec", "then", "true", "try", "type", "val", "when", "while", "with"],
            blockComment: (open: "(*", close: "*)"))
    case "fsharp", "fs", "f#":
        LanguageRules(
            keywords: ["and", "begin", "do", "done", "else", "exception", "false", "for", "fun", "function", "if", "in", "let", "match", "member", "module", "mutable", "namespace", "new", "of", "open", "rec", "then", "true", "try", "type", "use", "val", "when", "while", "with", "yield"],
            lineComments: ["//"], blockComment: (open: "(*", close: "*)"))
    case "matlab", "octave":
        LanguageRules(
            keywords: ["break", "case", "catch", "continue", "else", "elseif", "end", "for", "function", "global", "if", "otherwise", "return", "switch", "try", "while"],
            lineComments: ["%"], capitalizedMeansType: false)
    case "vim", "viml", "vimscript":
        LanguageRules(
            keywords: ["call", "elseif", "else", "endfunction", "endif", "endwhile", "function", "if", "let", "return", "set", "while"],
            lineComments: ["\""], capitalizedMeansType: false)
    case "tex", "latex":
        LanguageRules(lineComments: ["%"], capitalizedMeansType: false,
                      lineRules: [LineRule(pattern: #"^\s*(\\[a-zA-Z]+)"#, kind: .keyword)])
    // An unlabelled or unknown block stays plain rather than guessing wrong and coloring
    // ordinary prose — the same thing GitHub does.
    default:
        nil
    }
}

// MARK: - Tokenizer

/// Splits code into colored runs. Unknown languages come back as a single plain run.
func highlightCode(_ source: String, language: String) -> [CodeSpan] {
    guard let rules = rules(for: language), !source.isEmpty else {
        return [CodeSpan(text: source, kind: .plain)]
    }

    let characters = Array(source)
    var spans: [CodeSpan] = []
    var plain = ""
    var index = 0
    var inMarkupTag = false

    func flushPlain() {
        guard !plain.isEmpty else { return }
        spans.append(CodeSpan(text: plain, kind: .plain))
        plain.removeAll()
    }

    func emit(_ text: String, _ kind: CodeTokenKind) {
        guard !text.isEmpty else { return }
        flushPlain()
        spans.append(CodeSpan(text: text, kind: kind))
    }

    func matches(_ token: String, at position: Int) -> Bool {
        let token = Array(token)
        guard position + token.count <= characters.count else { return false }
        for offset in token.indices where characters[position + offset] != token[offset] {
            return false
        }
        return true
    }

    /// The rest of the current line, used by the structural rules.
    func line(from position: Int) -> String {
        var end = position
        while end < characters.count, characters[end] != "\n" { end += 1 }
        return String(characters[position..<end])
    }

    func keyword(_ word: String) -> Bool {
        rules.keywords.contains(word)
            || (rules.caseInsensitiveKeywords && rules.keywords.contains(word.lowercased()))
    }

    while index < characters.count {
        let character = characters[index]
        let atLineStart = index == 0 || characters[index - 1] == "\n"

        if atLineStart {
            let current = line(from: index)

            // A diff is read by its gutter, so whole lines are colored by what they represent.
            if rules.diff, !current.isEmpty {
                let kind: CodeTokenKind
                if current.hasPrefix("+++") || current.hasPrefix("---") {
                    kind = .comment
                } else if current.hasPrefix("@@") {
                    kind = .function
                } else if current.hasPrefix("+") {
                    kind = .diffAdded
                } else if current.hasPrefix("-") {
                    kind = .diffRemoved
                } else if current.hasPrefix("diff ") || current.hasPrefix("index ") {
                    kind = .comment
                } else {
                    kind = .plain
                }
                emit(current, kind)
                index += current.count
                continue
            }

            // Keys, sections, selectors, targets: the structure a keyword list cannot express.
            var matchedLineRule = false
            for rule in rules.lineRules {
                guard let regex = cachedRegex(rule.pattern),
                      let match = regex.firstMatch(in: current,
                                                   range: NSRange(current.startIndex..., in: current)),
                      match.numberOfRanges > 1,
                      let captured = Range(match.range(at: 1), in: current) else { continue }
                let prefix = String(current[current.startIndex..<captured.lowerBound])
                let token = String(current[captured])
                guard !token.isEmpty else { continue }
                plain += prefix
                emit(token, rule.kind)
                index += prefix.count + token.count
                matchedLineRule = true
                break
            }
            if matchedLineRule { continue }
        }

        if let block = rules.blockComment, matches(block.open, at: index) {
            let start = index
            index += block.open.count
            while index < characters.count, !matches(block.close, at: index) { index += 1 }
            index = min(index + block.close.count, characters.count)
            emit(String(characters[start..<index]), .comment)
            continue
        }

        if let marker = rules.lineComments.first(where: { matches($0, at: index) }) {
            // A shell comment only counts at a word boundary, so "#!/bin/sh" and a URL with a
            // fragment do not swallow the rest of the line.
            let precededByWord = index > 0 && (characters[index - 1].isLetter || characters[index - 1].isNumber)
            if (marker == "#" || marker == ";") && precededByWord {
                plain.append(character)
                index += 1
                continue
            }
            let start = index
            while index < characters.count, characters[index] != "\n" { index += 1 }
            emit(String(characters[start..<index]), .comment)
            continue
        }

        // Markup: <tag attribute="value">
        if rules.markup {
            if character == "<" {
                var cursor = index + 1
                if cursor < characters.count, characters[cursor] == "/" { cursor += 1 }
                if cursor < characters.count, characters[cursor].isLetter {
                    plain.append(contentsOf: characters[index..<cursor])
                    let nameStart = cursor
                    while cursor < characters.count,
                          characters[cursor].isLetter || characters[cursor].isNumber
                            || characters[cursor] == "-" || characters[cursor] == ":" {
                        cursor += 1
                    }
                    emit(String(characters[nameStart..<cursor]), .tag)
                    index = cursor
                    inMarkupTag = true
                    continue
                }
            }
            if character == ">" {
                inMarkupTag = false
                plain.append(character)
                index += 1
                continue
            }
            if inMarkupTag, character.isLetter {
                var cursor = index
                while cursor < characters.count,
                      characters[cursor].isLetter || characters[cursor].isNumber
                        || characters[cursor] == "-" || characters[cursor] == ":" {
                    cursor += 1
                }
                var lookahead = cursor
                while lookahead < characters.count, characters[lookahead] == " " { lookahead += 1 }
                if lookahead < characters.count, characters[lookahead] == "=" {
                    emit(String(characters[index..<cursor]), .property)
                    index = cursor
                    continue
                }
            }
        }

        if rules.tripleQuotes, character == "\"", matches("\"\"\"", at: index) {
            let start = index
            index += 3
            while index < characters.count, !matches("\"\"\"", at: index) { index += 1 }
            index = min(index + 3, characters.count)
            emit(String(characters[start..<index]), .string)
            continue
        }

        if rules.quotes.contains(character) {
            let start = index
            index += 1
            while index < characters.count {
                let current = characters[index]
                if current == "\\", index + 1 < characters.count {
                    index += 2
                    continue
                }
                // An unterminated quote ends at the line, so one stray apostrophe cannot paint
                // the rest of the block as a string.
                if current == "\n" { break }
                index += 1
                if current == character { break }
            }
            // A quoted key is the left side of a pair, not a value.
            var kind = CodeTokenKind.string
            if rules.stringKeys {
                var lookahead = index
                while lookahead < characters.count, characters[lookahead] == " " { lookahead += 1 }
                if lookahead < characters.count, characters[lookahead] == ":" { kind = .property }
            }
            emit(String(characters[start..<index]), kind)
            continue
        }

        if character.isNumber {
            let start = index
            while index < characters.count,
                  characters[index].isHexDigit || characters[index] == "." || characters[index] == "_"
                    || characters[index] == "x" || characters[index] == "b" {
                index += 1
            }
            emit(String(characters[start..<index]), .number)
            continue
        }

        if character.isLetter || character == "_" || character == "$" || character == "@"
            || character == "\\" && rules.lineComments.contains("%") {
            let start = index
            index += 1
            while index < characters.count,
                  characters[index].isLetter || characters[index].isNumber
                    || characters[index] == "_" || characters[index] == "$" || characters[index] == "@" {
                index += 1
            }
            let word = String(characters[start..<index])

            var next = index
            while next < characters.count, characters[next] == " " { next += 1 }
            let callSite = next < characters.count && characters[next] == "("

            let kind: CodeTokenKind
            if keyword(word) {
                kind = .keyword
            } else if rules.types.contains(word) {
                kind = .type
            } else if callSite {
                kind = .function
            } else if rules.capitalizedMeansType, let first = word.first, first.isUppercase {
                kind = .type
            } else {
                kind = .plain
            }

            if kind == .plain {
                plain += word
            } else {
                emit(word, kind)
            }
            continue
        }

        plain.append(character)
        index += 1
    }

    flushPlain()
    return spans
}
