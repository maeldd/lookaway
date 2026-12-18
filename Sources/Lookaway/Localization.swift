import Foundation

/// Chaîne localisée : la clé est le texte anglais, traduit via `<langue>.lproj/Localizable.strings`.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Chaîne localisée avec arguments au format `String(format:)`, nombres selon la région de l'utilisateur.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: .current, arguments: args)
}
