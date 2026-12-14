import Foundation

@main
struct APIUsageTests {
    static func main() throws {
        try testProviderBasedPartition()
        try testScannerSeparatesSameModelByProvider()
        try testCompressedRolloutAccounting()
        try testOpenRouterPricingCatalog()
        try testDeepSeekPrices()
        try testAstraPricingAndFallback()
        try testGPT6Prices()
        try testGPT56Prices()
        try testClaudeNewModelPrices()
        try testUnknownModelsRemainUnpriced()
        try testImportCanonicalizationAndWindowFiltering()
        try testVisibleSourceSelectorOptions()
        try testGeminiQuotaRefresh()
        print("APIUsageTests passed")
    }

    private static func testProviderBasedPartition() throws {
        for model in [
            "deepseek-v4-flash",
            "deepseek/deepseek-v4-flash",
            "deepseek-v4-pro",
            "deepseek-chat",
            "deepseek-reasoner"
        ] {
            try require(CodexUsagePartition.api.includes(modelName: model), "\(model) should be API-billed")
            try require(!CodexUsagePartition.codex.includes(modelName: model), "\(model) must not remain in Codex")
        }
        try require(CodexUsagePartition.api.includes(modelName: "gpt-5.6-sol", provider: "openrouter"), "OpenRouter provider must be API-billed even when the model name overlaps Codex")
        try require(CodexUsagePartition.api.includes(modelName: "anthropic/claude-sonnet-5", provider: "openai"), "provider-qualified model IDs must be API-billed")
        try require(CodexUsagePartition.api.includes(modelName: "gemini-3-pro", provider: "custom-gateway"), "custom non-subscription providers must be API-billed")
        try require(CodexUsagePartition.codex.includes(modelName: "gpt-5.6-sol", provider: "openai"), "OpenAI Codex subscription model should stay in Codex")
    }

    private static func testScannerSeparatesSameModelByProvider() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("api-provider-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let subscriptionRoot = root.appendingPathComponent("subscription", isDirectory: true)
        let apiRoot = root.appendingPathComponent("api", isDirectory: true)
        try FileManager.default.createDirectory(at: subscriptionRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: apiRoot, withIntermediateDirectories: true)
        try writeRollout(root: subscriptionRoot, name: "subscription", provider: "openai", model: "gpt-5.6-sol", total: 100)
        try writeRollout(root: subscriptionRoot, name: "openrouter", provider: "openrouter", model: "gpt-5.6-sol", total: 250)
        try writeRollout(root: apiRoot, name: "explicit-api-root", provider: "openai", model: "gpt-5.6-sol", total: 400)

        let scanner = CodexTokenScanner(rootURLs: [subscriptionRoot, apiRoot], apiRootURLs: [apiRoot])
        let codex = scanner.scan(days: 7, partition: .codex)
        let api = scanner.scan(days: 7, partition: .api)
        let all = scanner.scan(days: 7, partition: .all)
        try require(codex.usage.total == 100, "openai subscription event must remain in Codex")
        try require(api.usage.total == 650, "openrouter provider and explicit API root events must move to API")
        try require(all.usage.total == codex.usage.total + api.usage.total, "provider partitions must merge exactly once")
    }

    private static func testOpenRouterPricingCatalog() throws {
        let fixture = """
        {"data":[
          {"id":"anthropic/claude-test","canonical_slug":"anthropic/claude-test-20260806","pricing":{"prompt":"0.000003","completion":"0.000015","input_cache_read":"0.0000003","input_cache_write":"0.00000375"}},
          {"id":"openai/gpt-6.2-sol","canonical_slug":"openai/gpt-6.2-sol-20261117","pricing":{"prompt":"0.000002","completion":"0.000010","input_cache_read":"0.0000001","input_cache_write":"0.0000025"}},
          {"id":"openai/gpt-6.2-sol:batch","canonical_slug":"openai/gpt-6.2-sol-20261117","pricing":{"prompt":"0.000001","completion":"0.000005","input_cache_read":"0.00000005","input_cache_write":"0.00000125"}},
          {"id":"google/gemini-4-neon","canonical_slug":"google/gemini-4-neon-20261118","pricing":{"prompt":"0.000003","completion":"0.000015","input_cache_read":"0.00000015"}},
          {"id":"google/gemini-4-neon:batch","canonical_slug":"google/gemini-4-neon-20261118","pricing":{"prompt":"0.0000015","completion":"0.0000075","input_cache_read":"0.000000075"}}
        ]}
        """
        guard let parsed = OpenRouterPricingCatalog.parseCatalog(Data(fixture.utf8)),
              let rate = parsed.rates["anthropic/claude-test"],
              let datedSol = parsed.rates["openai/gpt-6.2-sol-20261117"],
              let datedNeon = parsed.rates["google/gemini-4-neon-20261118"] else {
            throw TestFailure(message: "OpenRouter fixture should parse")
        }
        try require(parsed.modelCount == 5, "catalog should retain the provider model count")
        try require(rate == APIModelRate(inputPerMillionUSD: 3, cachedInputPerMillionUSD: 0.3, outputPerMillionUSD: 15, cacheCreationInputPerMillionUSD: 3.75), "per-token OpenRouter prices should convert to per-million rates")
        try require(abs(datedSol.inputPerMillionUSD - 2) < 0.000_000_1, ":batch variant must not overwrite canonical_slug standard pricing for OpenAI")
        try require(abs(datedNeon.inputPerMillionUSD - 3) < 0.000_000_1, ":batch variant must not overwrite canonical_slug standard pricing for Gemini")

        let cacheRoot = FileManager.default.temporaryDirectory.appendingPathComponent("or-catalog-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: cacheRoot) }
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        let cacheURL = cacheRoot.appendingPathComponent("openrouter-model-pricing.json")
        struct TestCacheFile: Codable {
            let version: Int
            let fetchedAt: Date
            let modelCount: Int
            let rates: [String: APIModelRate]
        }
        let payload = try JSONEncoder().encode(TestCacheFile(version: 2, fetchedAt: Date(), modelCount: parsed.modelCount, rates: parsed.rates))
        try payload.write(to: cacheURL, options: .atomic)
        let catalog = OpenRouterPricingCatalog(cacheURL: cacheURL, endpointURL: URL(string: "https://example.com")!)
        try require(catalog.rate(for: "gpt-6.2-sol")?.inputPerMillionUSD == 2, "bare OpenAI model name should match openai/ prefix in OpenRouter")
        try require(catalog.rate(for: "gemini-4-neon-high")?.inputPerMillionUSD == 3, "Gemini reasoning-suffixed model should match google/ prefix in OpenRouter")
        try require(catalog.rate(for: "claude-test")?.inputPerMillionUSD == 3, "bare Claude model name should match anthropic/ prefix in OpenRouter")
    }

    private static func testCompressedRolloutAccounting() throws {
        guard let executable = RolloutDataReader.zstdExecutable else {
            throw TestFailure(message: "Compressed rollout tests require zstd")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("compressed-rollout-tests-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try writeRollout(root: root, name: "compressed", provider: "openai", model: "gpt-6.1-sol", total: 100)
        let plain = root.appendingPathComponent("rollout-compressed.jsonl")
        let archive = plain.appendingPathExtension("zst")
        let first = try Data(contentsOf: plain)
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let second = Data("{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"input_tokens\":175,\"cached_input_tokens\":0,\"output_tokens\":0,\"reasoning_output_tokens\":0,\"total_tokens\":175}}".utf8)
        func compress(_ data: Data) throws -> Data {
            let input = root.appendingPathComponent("frame-input")
            let output = root.appendingPathComponent("frame-output")
            try data.write(to: input)
            let process = Process()
            process.executableURL = executable
            process.arguments = ["--quiet", "--force", input.path, "-o", output.path]
            try process.run()
            process.waitUntilExit()
            try require(process.terminationStatus == 0, "fixture compression must succeed")
            return try Data(contentsOf: output)
        }
        // Codex's paginated format uses concatenated frames. Last record has no newline.
        let ignoredMessage = Data(("{\"type\":\"response_item\",\"payload\":{\"type\":\"message\",\"content\":\""
            + String(repeating: "x", count: 1_100_000) + "\"}}\n").utf8)
        let compressed = try compress(first + ignoredMessage) + compress(second)
        try compressed.write(to: archive)
        let decoded = try RolloutDataReader.read(archive)
        try require(decoded == first + second + Data([10]), "all frames and final unterminated record must survive while a message spanning read chunks is discarded")
        let overlapping = CodexTokenScanner(rootURL: root).scan(hours: 24)
        try require(overlapping.usage.total == 100, "plain and compressed representations must not double count")
        try FileManager.default.removeItem(at: plain)
        let scanner = CodexTokenScanner(rootURL: root)
        let events = scanner.scan(hours: 24, partition: .codex)
        let daily = scanner.scan(days: 7, partition: .codex)
        try require(events.usage.total == 175 && events.events == 2, "compressed cumulative counters must use deltas")
        try require(daily.usage.total == events.usage.total, "daily cache and rolling events must agree")
        try require(events.modelBreakdown.first?.name == "gpt-6.1-sol", "compressed model attribution must survive")
        try require(scanner.scanRepoInsights(days: 7).rows.reduce(Int64(0), { $0 + $1.tokens }) == 175, "repository insights must include compressed tokens")
        try require(CodexTokenScanner(rootURL: root).scan(hours: 24).usage.total == 175, "compressed disk cache must survive a new scanner")

        let broken = root.appendingPathComponent("rollout-corrupt.jsonl.zst")
        try Data("broken frame".utf8).write(to: broken)
        let retry = CodexTokenScanner(rootURL: root)
        try require(retry.scan(hours: 24).usage.total == 175, "corrupt archives must not invent tokens")
        try compressed.write(to: broken)
        try require(retry.scan(hours: 24).usage.total == 350, "a failed decode must remain retryable")
    }

    private static func testDeepSeekPrices() throws {
        let flash = APICostEstimator.estimate(
            usage: Usage(input: 1_000_000, output: 1_000_000, total: 2_000_000),
            modelName: "deepseek-v4-flash"
        )
        try require(abs(flash.usdValue - 0.42) < 0.000_000_1, "Flash input/output price should match DeepSeek official pricing")

        let pro = APICostEstimator.estimate(
            usage: Usage(input: 1_000_000, cachedInput: 1_000_000, output: 1_000_000, total: 2_000_000),
            modelName: "deepseek-v4-pro"
        )
        try require(abs(pro.usdValue - 0.873625) < 0.000_000_1, "Pro cached-input/output price should match DeepSeek official pricing")
    }

    private static func testUnknownModelsRemainUnpriced() throws {
        let report = TokenReport(
            usage: Usage(input: 1_000, total: 1_000),
            modelBreakdown: [ModelUsage(name: "unknown-provider/model", usage: Usage(input: 1_000, total: 1_000), events: 1, sessions: 1)]
        )
        let estimate = APICostEstimator.estimate(report: report)
        try require(estimate.usdValue == 0, "unknown models must not inherit a default price")
        try require(estimate.coveragePercent == 0, "unknown models must reduce price coverage")
    }

    private static func testAstraPricingAndFallback() throws {
        // Use the Work alias to exercise built-in prices without a live catalog.
        let usage = Usage(input: 300_000, cachedInput: 100_000, cacheCreationInput: 100_000, output: 100_000, reasoningOutput: 50_000, total: 400_000)
        let estimate = APICostEstimator.estimate(usage: usage, modelName: "gpt-6-astra-wm")
        try require(abs(estimate.usdValue - 7.35) < 0.000_000_1, "Astra must price fresh/cache-read/cache-write/output separately without double-counting reasoning")
        try require(estimate.coveragePercent == 100, "Astra tokens should be priced")
        for name in ["GPT-6 Astra", "gpt-6-astra", "openai/gpt-6-astra"] {
            try require(APICostEstimator.estimate(usage: usage, modelName: name).coveragePercent == 100, "Astra alias should be priced: \(name)")
        }
        try require(APICostEstimator.estimate(usage: usage, modelName: "gpt-6-unknown").coveragePercent == 0, "Unknown GPT-6 models must not inherit Astra prices")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("astra-catalog-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = CodexModelRoutingStore(codexHomeURL: root)
        try require(
            Array(store.loadModels().prefix(6).map(\.slug)) == ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6.1-terra", "gpt-6-astra", "gpt-6.1-sol", "gpt-6-luna"],
            "Offline model list should offer the GPT-6.2 and GPT-6 family"
        )

        let staleFixture = """
        {"models":[{"slug":"gpt-5.6-sol","display_name":"GPT-5.6-Sol","visibility":"list","priority":4,"supported_reasoning_levels":[{"effort":"medium","description":"Medium"}]}]}
        """
        try Data(staleFixture.utf8).write(to: root.appendingPathComponent("models_cache.json"))
        let staleModels = store.loadModels()
        try require(
            staleModels.map(\.slug) == ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6.1-terra", "gpt-6-astra", "gpt-6.1-sol", "gpt-6-luna", "gpt-5.6-sol"],
            "A stale non-empty Codex catalog should still offer each GPT-6 model once"
        )
        try require(staleModels[6].supportedReasoningEfforts == ["medium"], "Cached metadata should remain authoritative for cached models")

        let fixture = """
        {"models":[{"slug":"gpt-6-astra","display_name":"GPT-6-Astra","visibility":"list","supported_reasoning_levels":[{"effort":"high","description":"High"},{"effort":"ultra","description":"Ultra"}]}]}
        """
        try Data(fixture.utf8).write(to: root.appendingPathComponent("models_cache.json"))
        let liveModels = store.loadModels()
        try require(liveModels.map(\.slug) == ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6.1-terra", "gpt-6-astra", "gpt-6.1-sol", "gpt-6-luna"], "Missing GPT-6 entries should be added without duplicating Astra")
        try require(liveModels.first(where: { $0.slug == "gpt-6-astra" })?.supportedReasoningEfforts == ["high", "ultra"], "Live Codex catalog must remain authoritative")
        for model in ["gpt-6.2-sol", "gpt-6.2-astra", "gpt-6.1-terra", "gpt-6-astra", "gpt-6.1-sol", "gpt-6-luna"] {
            try require(APICostEstimator.estimate(usage: usage, modelName: model).coveragePercent == 100, "GPT-6 model should use its published API rate: \(model)")
        }
        try store.writeGlobal(CodexConfigSelection(model: "gpt-6.1-sol", reasoningEffort: "high"))
        try require(store.loadSnapshot().global.model == "gpt-6.1-sol", "GPT-6.1 Sol should be selectable as a global default")
        let projectConfig = root.appendingPathComponent("project/.codex/config.toml")
        try store.writeSelection(CodexConfigSelection(model: "gpt-6-luna", reasoningEffort: "high"), at: projectConfig)
        let projectSelection = try store.readSelection(at: projectConfig)
        try require(projectSelection.model == "gpt-6-luna", "GPT-6 Luna should be selectable as a project default")
        try require(BuiltInAPIModelRates.rate(for: "gpt-6-unknown") == nil, "Unknown GPT-6 names must not inherit a published rate")
    }

    private static func testGPT6Prices() throws {
        let expected: [(String, Double)] = [
            ("gpt-6.2-astra", 58.4),
            ("gpt-6.2-sol", 14.6),
            ("gpt-6.1-terra", 7.3),
            ("gpt-6-astra", 73.5),
            ("gpt-6.1-sol", 14.6),
            ("gpt-6-sol", 14.7),
            ("gpt-6-luna", 0.735)
        ]
        for (model, usd) in expected {
            for alias in [model, "\(model)-wm", "openai/\(model)"] {
                let rate = try requireRate(alias)
                let estimated = (
                    rate.inputPerMillionUSD + rate.cachedInputPerMillionUSD
                        + (rate.cacheCreationInputPerMillionUSD ?? 0) + rate.outputPerMillionUSD
                )
                try require(abs(estimated - usd) < 0.000_000_1, "\(alias) should use official Standard short-context rates")
            }
        }
        try require(BuiltInAPIModelRates.rate(for: "gemini-4-neon-high")?.inputPerMillionUSD == 3, "Gemini 4 Neon fallback should be present")
        try require(BuiltInAPIModelRates.rate(for: "anthropic/claude-opus-5.5")?.inputPerMillionUSD == 4, "Dot-formatted Claude Opus 5.5 should match built-in rate")
    }

    private static func requireRate(_ model: String) throws -> APIModelRate {
        guard let rate = BuiltInAPIModelRates.rate(for: model) else {
            throw TestFailure(message: "Missing built-in price for \(model)")
        }
        return rate
    }

    private static func testGPT56Prices() throws {
        let usage = Usage(input: 2_000_000, cachedInput: 1_000_000, output: 1_000_000, total: 3_000_000)
        let expected: [(String, Double)] = [
            ("gpt-5.6-sol", 24.4),
            ("gpt-5.6-terra", 14.2),
            ("gpt-5.6-luna", 1.42)
        ]
        for (model, usd) in expected {
            let estimate = APICostEstimator.estimate(usage: usage, modelName: model)
            try require(abs(estimate.usdValue - usd) < 0.000_000_1, "\(model) should use the current official API price")
        }
    }

    private static func testClaudeNewModelPrices() throws {
        let expected: [(String, APIModelRate)] = [
            ("claude-fable-5-1", APIModelRate(inputPerMillionUSD: 10, cachedInputPerMillionUSD: 0.25, outputPerMillionUSD: 50, cacheCreationInputPerMillionUSD: 12.5, cacheCreationInput1hPerMillionUSD: 20)),
            ("claude-mythos-5-1", APIModelRate(inputPerMillionUSD: 10, cachedInputPerMillionUSD: 0.25, outputPerMillionUSD: 50, cacheCreationInputPerMillionUSD: 12.5, cacheCreationInput1hPerMillionUSD: 20)),
            ("claude-opus-5-5", APIModelRate(inputPerMillionUSD: 4, cachedInputPerMillionUSD: 0.2, outputPerMillionUSD: 20, cacheCreationInputPerMillionUSD: 5, cacheCreationInput1hPerMillionUSD: 8))
        ]
        for (model, rate) in expected {
            let direct = try requireRate(model)
            let qualified = try requireRate("anthropic/\(model)")
            try require(direct == rate, "\(model) should use Anthropic's published rates")
            try require(qualified == rate, "Provider-qualified \(model) should use the same rates")
        }
        let oldFable = try requireRate("claude-fable-5")
        let oldOpus = try requireRate("claude-opus-5")
        try require(oldFable.cachedInputPerMillionUSD == 1, "Fable 5 must retain its older cache price")
        try require(oldOpus.inputPerMillionUSD == 5, "Opus 5 must retain its older input price")
    }

    private static func testImportCanonicalizationAndWindowFiltering() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("api-usage-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("api-usage.json")
        let fixture = """
        {
          "by_day": [
            {
              "day": "2026-08-01",
              "usage": {"input_tokens": 1000, "output_tokens": 100, "total_tokens": 1100},
              "models": [
                {"model": "deepseek-chat", "usage": {"input_tokens": 600, "output_tokens": 60, "total_tokens": 660}},
                {"model": "deepseek-reasoner", "usage": {"input_tokens": 400, "output_tokens": 40, "total_tokens": 440}}
              ]
            },
            {
              "day": "2026-08-06",
              "usage": {"input_tokens": 2000, "output_tokens": 200, "total_tokens": 2200},
              "models": [
                {"model": "deepseek/deepseek-v4-pro", "usage": {"input_tokens": 2000, "output_tokens": 200, "total_tokens": 2200}}
              ]
            }
          ]
        }
        """
        try Data(fixture.utf8).write(to: url, options: .atomic)

        let full = ExternalAPIUsageStore.readReport(url: url)
        try require(full.usage.total == 3_300, "full import should aggregate every day")
        try require(full.modelBreakdown.map(\.name).sorted() == ["deepseek-v4-flash", "deepseek-v4-pro"], "legacy aliases and provider prefixes should canonicalize")

        let now = ISO8601DateFormatter().date(from: "2026-08-06T12:00:00Z")!
        let day = ExternalAPIUsageStore.readReport(window: .day, url: url, now: now)
        try require(day.usage.total == 2_200, "24h import should exclude older day buckets")
        try require(day.modelBreakdown.map(\.name) == ["deepseek-v4-pro"], "24h model totals should come from selected days")

        let week = ExternalAPIUsageStore.readReport(window: .week, url: url, now: now)
        try require(week.usage.total == 3_300, "7d import should include both fixture days")
    }

    private static func testVisibleSourceSelectorOptions() throws {
        try require(
            QuotaViewOption.selectorOptions(for: [.api]) == [.api],
            "a single API source should not show a redundant total option"
        )
        try require(
            QuotaViewOption.selectorOptions(for: [.claude, .api]) == [.all, .claude, .api],
            "Claude + API should show a total containing only those sources"
        )
        try require(
            QuotaViewOption.selectorOptions(for: [.api, .codex, .claude]) == [.all, .codex, .claude, .api],
            "source selector order should remain stable regardless of stored order"
        )
    }

    private static func testGeminiQuotaRefresh() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = GeminiStatuslineStore(url: url)
        let legacy = #"{"capturedAt":100,"primary":{"usedPercent":25,"windowMinutes":300}}"#
        try Data(legacy.utf8).write(to: url)
        try require(store.read()?.liveRateLimit?.planType == "antigravity-statusline", "keep legacy cache readable")

        let usage = """
        {"command":{"name":"usage","data":{"groups":[
          {"buckets":[{"id":"3p-5h","remaining_fraction":0.12}]},
          {"buckets":[
            {"id":"gemini-weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},
            {"id":"gemini-5h","remaining_fraction":0,"reset_time":"2026-12-08T11:15:27.123Z"}
          ]}
        ]}}}
        """
        let snapshot = try store.captureUsage(Data(usage.utf8))
        try require(snapshot?.primary?.remainingPercent == 0, "show exhausted Gemini quota")
        try require(snapshot?.secondary?.remainingPercent == 100, "show full weekly quota")
        try require(snapshot?.primary?.resetsAt != nil && snapshot?.secondary?.resetsAt == nil, "ignore epoch resets")
        try require(snapshot?.liveRateLimit?.planType == "antigravity-usage", "identify the direct query")
        let invalid = usage.replacingOccurrences(of: #""remaining_fraction":1,"#, with: #""remaining_fraction":true,"#)
        _ = try store.captureUsage(Data(invalid.utf8))
        try require(store.read()?.capturedAt == snapshot?.capturedAt, "reject malformed partial updates")
        let hook = #"{"quota":{"gemini-5h":{"remainingFraction":0.75}}}"#
        let interactive = try store.capture(stdinData: Data(hook.utf8))
        try require(interactive?.primary?.remainingPercent == 75, "continue accepting interactive status lines")
        let profile = GeminiCLIQuotaRefresher.sandboxProfile
        try require(profile.contains("(deny process-exec"), "keep plugin subprocesses blocked in Gemini quota sandbox")
        try require(profile.contains(#"(literal "/usr/bin/security")"#), "allow Keychain helper in Gemini quota sandbox")
        try require(profile.contains(#"(literal "/usr/sbin/scutil")"#), "allow scutil system proxy discovery in Gemini quota sandbox")
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else {
            throw TestFailure(message: message)
        }
    }

    private static func writeRollout(root: URL, name: String, provider: String, model: String, total: Int64) throws {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let rows = [
            "{\"timestamp\":\"\(timestamp)\",\"type\":\"session_meta\",\"payload\":{\"model_provider\":\"\(provider)\"}}",
            "{\"timestamp\":\"\(timestamp)\",\"type\":\"turn_context\",\"payload\":{\"model\":\"\(model)\",\"effort\":\"high\"}}",
            "{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"input_tokens\":\(total),\"cached_input_tokens\":0,\"output_tokens\":0,\"reasoning_output_tokens\":0,\"total_tokens\":\(total)}}"
        ]
        try Data((rows.joined(separator: "\n") + "\n").utf8).write(
            to: root.appendingPathComponent("rollout-\(name).jsonl"),
            options: .atomic
        )
    }
}

private struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
