import Foundation

struct APIModelRate: Codable, Equatable {
    let inputPerMillionUSD: Double
    let cachedInputPerMillionUSD: Double
    let outputPerMillionUSD: Double
    var cacheCreationInputPerMillionUSD: Double? = nil
    var cacheCreationInput1hPerMillionUSD: Double? = nil
}

enum BuiltInAPIModelRates {
    static func rate(for modelName: String) -> APIModelRate? {
        let name = modelName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let dashedName = name.replacingOccurrences(of: #"(\d)\.(\d)"#, with: "$1-$2", options: .regularExpression)
        // Standard API-equivalent rates, not subscription charges. Aggregate
        // usage cannot reconstruct per-request long-context or Fast surcharges.
        // https://developers.openai.com/api/docs/pricing
        if ["gpt-6.2-astra", "gpt-6.2 astra", "gpt-6.2-astra-wm", "openai/gpt-6.2-astra"].contains(name)
            || name.hasPrefix("gpt-6.2-astra-") || name.hasPrefix("openai/gpt-6.2-astra-") {
            return APIModelRate(inputPerMillionUSD: 8, cachedInputPerMillionUSD: 0.4, outputPerMillionUSD: 40, cacheCreationInputPerMillionUSD: 10)
        }
        if ["gpt-6.2-sol", "gpt-6.2 sol", "gpt-6.2-sol-wm", "openai/gpt-6.2-sol"].contains(name)
            || name.hasPrefix("gpt-6.2-sol-") || name.hasPrefix("openai/gpt-6.2-sol-") {
            return APIModelRate(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.1, outputPerMillionUSD: 10, cacheCreationInputPerMillionUSD: 2.5)
        }
        if ["gpt-6.1-terra", "gpt-6.1 terra", "gpt-6.1-terra-wm", "openai/gpt-6.1-terra"].contains(name)
            || name.hasPrefix("gpt-6.1-terra-") || name.hasPrefix("openai/gpt-6.1-terra-") {
            return APIModelRate(inputPerMillionUSD: 1, cachedInputPerMillionUSD: 0.05, outputPerMillionUSD: 5, cacheCreationInputPerMillionUSD: 1.25)
        }
        if ["gpt-6-astra", "gpt-6 astra", "gpt-6-astra-wm", "openai/gpt-6-astra"].contains(name) {
            return APIModelRate(inputPerMillionUSD: 10, cachedInputPerMillionUSD: 1, outputPerMillionUSD: 50, cacheCreationInputPerMillionUSD: 12.5)
        }
        if ["gpt-6.1-sol", "gpt-6.1 sol", "gpt-6.1-sol-wm", "openai/gpt-6.1-sol"].contains(name) {
            return APIModelRate(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.1, outputPerMillionUSD: 10, cacheCreationInputPerMillionUSD: 2.5)
        }
        // Keep the former Sol rate for historical usage records.
        if ["gpt-6-sol", "gpt-6 sol", "gpt-6-sol-wm", "openai/gpt-6-sol"].contains(name) {
            return APIModelRate(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 10, cacheCreationInputPerMillionUSD: 2.5)
        }
        if ["gpt-6-luna", "gpt-6 luna", "gpt-6-luna-wm", "openai/gpt-6-luna"].contains(name) {
            return APIModelRate(inputPerMillionUSD: 0.1, cachedInputPerMillionUSD: 0.01, outputPerMillionUSD: 0.5, cacheCreationInputPerMillionUSD: 0.125)
        }
        // Offline fallback rates for Gemini 4 models (OpenRouter catalog takes precedence when cached).
        if name.contains("gemini-4-neon") || name.contains("gemini-neon") {
            return APIModelRate(inputPerMillionUSD: 3, cachedInputPerMillionUSD: 0.15, outputPerMillionUSD: 15, cacheCreationInputPerMillionUSD: 0.0833333333333333)
        }
        if name.contains("gemini-4-hydrogen") || name.contains("gemini-hydrogen") {
            return APIModelRate(inputPerMillionUSD: 1.5, cachedInputPerMillionUSD: 0.075, outputPerMillionUSD: 7.5, cacheCreationInputPerMillionUSD: 0.0833333333333333)
        }
        if name.contains("gemini-4-carbon") || name.contains("gemini-carbon") {
            return APIModelRate(inputPerMillionUSD: 4, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 20, cacheCreationInputPerMillionUSD: 0.375)
        }
        if name.contains("gemini-4-argon") || name.contains("gemini-argon") {
            return APIModelRate(inputPerMillionUSD: 4, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 20, cacheCreationInputPerMillionUSD: 0.375)
        }
        if name.contains("mimo-v2.5-pro") {
            return APIModelRate(inputPerMillionUSD: 0.435, cachedInputPerMillionUSD: 0.0036, outputPerMillionUSD: 0.87)
        }
        if name == "ox alpha free" || name == "ox-alpha" || name == "stealth/ox-alpha" || name == "x-preview-f-free" {
            return APIModelRate(inputPerMillionUSD: 0, cachedInputPerMillionUSD: 0, outputPerMillionUSD: 0)
        }
        if name.contains("deepseek-v4-pro") {
            return APIModelRate(inputPerMillionUSD: 0.435, cachedInputPerMillionUSD: 0.003625, outputPerMillionUSD: 0.87)
        }
        if (name.contains("deepseek-v4-flash") && !name.contains("vision"))
            || name.contains("deepseek-chat")
            || name.contains("deepseek-reasoner") {
            return APIModelRate(inputPerMillionUSD: 0.14, cachedInputPerMillionUSD: 0.0028, outputPerMillionUSD: 0.28)
        }
        // https://developers.openai.com/api/docs/models
        if name.contains("gpt-5.6-luna") || name.contains("gpt-5.6 luna") {
            return APIModelRate(inputPerMillionUSD: 0.2, cachedInputPerMillionUSD: 0.02, outputPerMillionUSD: 1.2, cacheCreationInputPerMillionUSD: 0.25)
        }
        if name.contains("gpt-5.6-terra") || name.contains("gpt-5.6 terra") {
            return APIModelRate(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 12, cacheCreationInputPerMillionUSD: 2.5)
        }
        if name.contains("gpt-5.6-sol") || name.contains("gpt-5.6 sol") || name == "gpt-5.6" {
            return APIModelRate(inputPerMillionUSD: 4, cachedInputPerMillionUSD: 0.4, outputPerMillionUSD: 20, cacheCreationInputPerMillionUSD: 5)
        }
        if name.contains("gpt-5.5") && name.contains("cyber") {
            return APIModelRate(inputPerMillionUSD: 20, cachedInputPerMillionUSD: 2, outputPerMillionUSD: 120)
        }
        if name.contains("gpt-5.5") {
            return APIModelRate(inputPerMillionUSD: 5, cachedInputPerMillionUSD: 0.5, outputPerMillionUSD: 30)
        }
        if name.contains("gpt-5.4-mini") || name.contains("gpt-5.4 mini") {
            return APIModelRate(inputPerMillionUSD: 0.75, cachedInputPerMillionUSD: 0.075, outputPerMillionUSD: 4.5)
        }
        if name.contains("gpt-5.4") {
            return APIModelRate(inputPerMillionUSD: 2.5, cachedInputPerMillionUSD: 0.25, outputPerMillionUSD: 15)
        }
        if name.contains("gpt-5.3-codex-spark") {
            return APIModelRate(inputPerMillionUSD: 1.75, cachedInputPerMillionUSD: 0.175, outputPerMillionUSD: 14)
        }
        if name.contains("gpt-5.3-codex") || name.contains("gpt-5.2-codex") || name.contains("gpt-5.2") || name.contains("gpt-5-codex") {
            return APIModelRate(inputPerMillionUSD: 1.75, cachedInputPerMillionUSD: 0.175, outputPerMillionUSD: 14)
        }
        if dashedName.contains("claude-sonnet-5") {
            // Anthropic kept the launch rates as standard pricing after 2026-08-31.
            return APIModelRate(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 10, cacheCreationInputPerMillionUSD: 2.5, cacheCreationInput1hPerMillionUSD: 4)
        }
        // https://platform.claude.com/docs/en/about-claude/pricing
        if dashedName.contains("claude-fable-5-1") || dashedName.contains("claude-mythos-5-1") {
            return APIModelRate(inputPerMillionUSD: 10, cachedInputPerMillionUSD: 0.25, outputPerMillionUSD: 50, cacheCreationInputPerMillionUSD: 12.5, cacheCreationInput1hPerMillionUSD: 20)
        }
        if dashedName.contains("claude-fable-5") || dashedName.contains("claude-mythos-5") {
            return APIModelRate(inputPerMillionUSD: 10, cachedInputPerMillionUSD: 1, outputPerMillionUSD: 50, cacheCreationInputPerMillionUSD: 12.5, cacheCreationInput1hPerMillionUSD: 20)
        }
        if dashedName.contains("claude-opus-5-5") {
            return APIModelRate(inputPerMillionUSD: 4, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 20, cacheCreationInputPerMillionUSD: 5, cacheCreationInput1hPerMillionUSD: 8)
        }
        if dashedName.contains("claude-opus-5")
            || dashedName.contains("claude-opus-4-8")
            || dashedName.contains("claude-opus-4-7")
            || dashedName.contains("claude-opus-4-6")
            || dashedName.contains("claude-opus-4-5") {
            return APIModelRate(inputPerMillionUSD: 5, cachedInputPerMillionUSD: 0.5, outputPerMillionUSD: 25, cacheCreationInputPerMillionUSD: 6.25, cacheCreationInput1hPerMillionUSD: 10)
        }
        if dashedName.contains("claude-opus-4-1") || dashedName.contains("claude-opus-4") {
            return APIModelRate(inputPerMillionUSD: 15, cachedInputPerMillionUSD: 1.5, outputPerMillionUSD: 75, cacheCreationInputPerMillionUSD: 18.75, cacheCreationInput1hPerMillionUSD: 30)
        }
        if dashedName.contains("claude-sonnet-4-6") || dashedName.contains("claude-sonnet-4-5") {
            return APIModelRate(inputPerMillionUSD: 3, cachedInputPerMillionUSD: 0.3, outputPerMillionUSD: 15, cacheCreationInputPerMillionUSD: 3.75, cacheCreationInput1hPerMillionUSD: 6)
        }
        if dashedName.contains("claude-haiku-4-5") {
            return APIModelRate(inputPerMillionUSD: 1, cachedInputPerMillionUSD: 0.1, outputPerMillionUSD: 5, cacheCreationInputPerMillionUSD: 1.25, cacheCreationInput1hPerMillionUSD: 2)
        }
        if dashedName.contains("claude-haiku-3") {
            return APIModelRate(inputPerMillionUSD: 0.25, cachedInputPerMillionUSD: 0.025, outputPerMillionUSD: 1.25, cacheCreationInputPerMillionUSD: 0.3, cacheCreationInput1hPerMillionUSD: 0.5)
        }
        return nil
    }
}
