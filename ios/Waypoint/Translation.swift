import Foundation

/// The translation of a text that reaches a view as a plain string, such as an error or a button title.
func tr(_ text: String) -> String { Bundle.main.localizedString(forKey: text, value: text, table: nil) }
