mod console;

use rquickjs::{CatchResultExt, CaughtError, Context, Function, Runtime, Value};
use std::time::{Duration, Instant};

const ENTRY: &str = "main";

// A script that outlives its budget is a loop the user cannot otherwise escape,
// since the evaluation blocks the profile from being applied.
#[derive(Debug, PartialEq, Eq)]
struct Budget {
    memory: usize,
    output: usize,
    time: Duration,
}

impl Budget {
    // A deep copy of a profile with non-Latin names takes about 13 times its size.
    fn for_input(bytes: usize) -> Self {
        Self {
            memory: bytes.saturating_mul(16).max(256 << 20),
            output: bytes.saturating_mul(2).max(64 << 20),
            time: Duration::from_secs((bytes >> 21) as u64).max(Duration::from_secs(10)),
        }
    }
}

pub fn evaluate(script: &str, config: &str) -> Result<String, String> {
    evaluate_within(script, config, Budget::for_input(config.len()))
}

fn evaluate_within(script: &str, config: &str, budget: Budget) -> Result<String, String> {
    let runtime = Runtime::new().map_err(|e| format!("{e}"))?;
    runtime.set_memory_limit(budget.memory);
    let deadline = Instant::now() + budget.time;
    runtime.set_interrupt_handler(Some(Box::new(move || Instant::now() >= deadline)));

    let context = Context::full(&runtime).map_err(|e| format!("{e}"))?;
    context.with(|ctx| {
        let explain = |error: CaughtError<'_>| describe(error, budget.memory);
        console::install(&ctx).catch(&ctx).map_err(explain)?;
        ctx.eval::<Value, _>(script.as_bytes())
            .catch(&ctx)
            .map_err(explain)?;
        // Evaluated as an expression rather than read off `globals()` because a
        // top-level `const main = ...` is a global lexical binding, not a
        // property of globalThis.
        let entry: Function = ctx
            .eval(ENTRY.as_bytes())
            .map_err(|_| format!("script does not define {ENTRY}()"))?;
        let parsed: Value = ctx.json_parse(config).catch(&ctx).map_err(|error| {
            out_of_memory(&error, budget.memory)
                .unwrap_or_else(|| "profile is not valid JSON".to_owned())
        })?;
        let result: Value = entry.call((parsed,)).catch(&ctx).map_err(explain)?;
        let result = match result.as_promise() {
            Some(promise) => promise.finish::<Value>().catch(&ctx).map_err(|error| {
                match error {
                    // `finish` drains the job queue and gives up once it is empty,
                    // which only happens for a promise waiting on a timer or I/O.
                    CaughtError::Error(rquickjs::Error::WouldBlock) => {
                        format!("{ENTRY}() returned a Promise that did not settle")
                    }
                    other => explain(other),
                }
            })?,
            None => result,
        };
        if result.is_undefined() || result.is_null() {
            return Ok(config.to_owned());
        }
        let json = ctx
            .json_stringify(result)
            .catch(&ctx)
            .map_err(explain)?
            .ok_or_else(|| format!("{ENTRY}() returned a value that is not JSON"))?;
        let text = json
            .to_string()
            .map_err(|error| match error {
                // rquickjs says Unknown here and leaves the exception pending.
                rquickjs::Error::Unknown => rquickjs::Error::Exception,
                other => other,
            })
            .catch(&ctx)
            .map_err(explain)?;
        if text.len() > budget.output {
            return Err(format!(
                "{ENTRY}() output exceeds {} MiB",
                budget.output >> 20
            ));
        }
        Ok(text)
    })
}

fn out_of_memory(error: &CaughtError<'_>, limit: usize) -> Option<String> {
    let message = format!("script ran out of memory (limit {} MiB)", limit >> 20);
    match error {
        CaughtError::Exception(exception)
            if exception
                .get::<_, String>("name")
                .is_ok_and(|name| name == "InternalError")
                && exception.message().as_deref() == Some("out of memory") =>
        {
            Some(message)
        }
        // QuickJS throws null when it cannot even allocate the error.
        CaughtError::Value(value) if value.is_null() => Some(message + ", or threw null"),
        _ => None,
    }
}

fn describe(error: CaughtError<'_>, memory_limit: usize) -> String {
    if let Some(message) = out_of_memory(&error, memory_limit) {
        return message;
    }
    match error {
        CaughtError::Exception(exception) => {
            let message = exception.message().unwrap_or_else(|| exception.to_string());
            match exception.stack() {
                Some(stack) if !stack.trim().is_empty() => format!("{message}\n{}", stack.trim()),
                _ => message,
            }
        }
        other => other.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{json, Value as Json};

    fn run(script: &str, config: Json) -> Result<Json, String> {
        evaluate(script, &config.to_string()).map(|out| serde_json::from_str(&out).unwrap())
    }

    #[test]
    fn returns_the_object_main_produced() {
        let result = run(
            "function main(config) { config.mode = 'global'; return config }",
            json!({ "mode": "rule" }),
        )
        .unwrap();

        assert_eq!(result, json!({ "mode": "global" }));
    }

    #[test]
    fn accepts_a_lexically_declared_arrow_function_entry() {
        let result = run(
            "const main = (config) => { return config; }",
            json!({ "mode": "rule" }),
        )
        .unwrap();

        assert_eq!(result, json!({ "mode": "rule" }));
    }

    #[test]
    fn keeps_the_profile_when_main_returns_nothing() {
        let result = run("function main(config) {}", json!({ "mode": "rule" })).unwrap();

        assert_eq!(result, json!({ "mode": "rule" }));
    }

    #[test]
    fn resolves_a_promise_main_returns() {
        let result = run(
            "async function main(config) { config.mode = 'global'; return config }",
            json!({ "mode": "rule" }),
        )
        .unwrap();

        assert_eq!(result, json!({ "mode": "global" }));
    }

    #[test]
    fn reports_the_rejection_of_a_promise_main_returns() {
        let error = run(
            "async function main() { throw new Error('bad profile') }",
            json!({}),
        )
        .unwrap_err();

        assert!(error.contains("bad profile"), "{error}");
    }

    #[test]
    fn reports_a_promise_that_never_settles() {
        let error = run(
            "function main() { return new Promise(() => {}) }",
            json!({}),
        )
        .unwrap_err();

        assert!(error.contains("did not settle"), "{error}");
    }

    #[test]
    fn reports_a_missing_entry_point() {
        let error = run("const value = 1", json!({})).unwrap_err();

        assert!(error.contains("main()"), "{error}");
    }

    #[test]
    fn reports_the_message_and_stack_of_a_thrown_error() {
        let error = run(
            "function main() { throw new Error('bad profile') }",
            json!({}),
        )
        .unwrap_err();

        assert!(error.contains("bad profile"), "{error}");
        assert!(error.contains("main"), "{error}");
    }

    #[test]
    fn reports_a_syntax_error_with_its_location() {
        let error = run("function main( {", json!({})).unwrap_err();

        assert!(error.contains(":1:"), "{error}");
    }

    #[test]
    fn stops_a_script_that_never_finishes() {
        let started = Instant::now();
        let error = evaluate_within(
            "function main() { while (true) {} }",
            "{}",
            Budget {
                time: Duration::from_millis(100),
                ..Budget::for_input(2)
            },
        )
        .unwrap_err();

        assert!(error.contains("interrupted"), "{error}");
        assert!(started.elapsed() < Duration::from_secs(5));
    }

    #[test]
    fn console_calls_do_not_stop_a_script() {
        let result = run(
            "function main(config) { console.log('a', 1); console.error({}); return config }",
            json!({ "mode": "rule" }),
        )
        .unwrap();

        assert_eq!(result, json!({ "mode": "rule" }));
    }

    #[test]
    fn supports_the_language_features_profile_scripts_use() {
        let script = r#"
            const regions = new Map([['HK', '🇭🇰']]);
            function main(config) {
              const names = [...new Set(config.proxies.map((proxy) => proxy.name))];
              const flag = regions.get('HK') ?? '';
              return {
                ...config,
                names: names.map((name) => `${flag} ${name}`.trim()),
                first: config.proxies?.[0]?.name ?? null,
                entries: Object.fromEntries(names.map((name, index) => [name, index])),
              };
            }
        "#;

        let result = run(
            script,
            json!({ "proxies": [{ "name": "a" }, { "name": "b" }, { "name": "a" }] }),
        )
        .unwrap();

        assert_eq!(result["names"], json!(["🇭🇰 a", "🇭🇰 b"]));
        assert_eq!(result["first"], json!("a"));
        assert_eq!(result["entries"], json!({ "a": 0, "b": 1 }));
    }

    const MIB: usize = 1 << 20;

    fn padded_profile(bytes: usize) -> String {
        json!({ "padding": "a".repeat(bytes) }).to_string()
    }

    fn with_memory(memory: usize) -> Budget {
        Budget {
            memory,
            ..Budget::for_input(0)
        }
    }

    #[test]
    fn an_ordinary_profile_gets_the_floor_budgets() {
        let floor = Budget {
            memory: 256 * MIB,
            output: 64 * MIB,
            time: Duration::from_secs(10),
        };

        assert_eq!(Budget::for_input(2), floor);
        assert_eq!(Budget::for_input(16 * MIB), floor);
    }

    #[test]
    fn a_large_profile_gets_budgets_in_proportion() {
        assert_eq!(
            Budget::for_input(80 * MIB),
            Budget {
                memory: 1280 * MIB,
                output: 160 * MIB,
                time: Duration::from_secs(40),
            },
        );
    }

    #[test]
    fn memory_follows_the_size_of_the_profile() {
        let script = "function main() { new ArrayBuffer(300 << 20); return {} }";

        let error = evaluate(script, "{}").unwrap_err();

        assert_eq!(error, "script ran out of memory (limit 256 MiB)");
        assert_eq!(evaluate(script, &padded_profile(24 * MIB)).unwrap(), "{}");
    }

    #[test]
    fn output_follows_the_size_of_the_profile() {
        let script = "function main(c) { return [c.padding, c.padding.slice(10 << 20)] }";

        let output = evaluate(script, &padded_profile(40 * MIB)).unwrap();

        assert!(output.len() > 64 * MIB, "{}", output.len());
    }

    #[test]
    fn refuses_output_past_the_budget() {
        let error = run("function main() { return 'a'.repeat(65 << 20) }", json!({})).unwrap_err();

        assert_eq!(error, "main() output exceeds 64 MiB");
    }

    #[test]
    fn says_memory_ran_out_when_the_profile_does_not_fit() {
        let error = evaluate_within(
            "function main(config) { return config }",
            &padded_profile(8 * MIB),
            with_memory(4 * MIB),
        )
        .unwrap_err();

        assert!(
            error.starts_with("script ran out of memory (limit 4 MiB)"),
            "{error}"
        );
    }

    #[test]
    fn says_memory_ran_out_when_the_script_fills_it() {
        let error = evaluate_within(
            "function main() { const kept = []; while (true) kept.push({}) }",
            "{}",
            with_memory(4 * MIB),
        )
        .unwrap_err();

        assert!(
            error.starts_with("script ran out of memory (limit 4 MiB)"),
            "{error}"
        );
    }

    #[test]
    fn says_memory_ran_out_when_the_result_cannot_be_read_back() {
        let error = evaluate_within(
            "function main() { globalThis.kept = '中'.repeat(4 << 20); return kept }",
            "{}",
            with_memory(27 * MIB),
        )
        .unwrap_err();

        assert_eq!(error, "script ran out of memory (limit 27 MiB)");
    }

    #[test]
    fn keeps_an_error_the_script_words_like_running_out_of_memory() {
        let error = run(
            "function main() { throw new Error('out of memory') }",
            json!({}),
        )
        .unwrap_err();

        assert!(error.starts_with("out of memory\n"), "{error}");
    }

    #[test]
    fn names_memory_when_all_that_was_thrown_is_null() {
        let error = run("function main() { throw null }", json!({})).unwrap_err();

        assert_eq!(
            error,
            "script ran out of memory (limit 256 MiB), or threw null"
        );
    }

    fn extension_fixture() -> Json {
        let script = include_str!("../../tests/fixtures/profile_script.js");
        let config = include_str!("../../tests/fixtures/profile_config.json");

        serde_json::from_str(&evaluate(script, config).unwrap()).unwrap()
    }

    #[test]
    fn runs_a_profile_extension_end_to_end() {
        let result = extension_fixture();
        let proxies = result["proxies"].as_array().unwrap();
        let groups = result["proxy-groups"].as_array().unwrap();
        let rules = result["rules"].as_array().unwrap();

        assert_eq!(proxies.len(), 10);
        assert_eq!(groups.len(), 17);
        assert_eq!(rules.len(), 12);
        assert_eq!(rules.last().unwrap(), &json!("MATCH,手动选择"));
    }

    #[test]
    fn the_extension_renames_nodes_and_rewrites_the_chains_through_them() {
        let result = extension_fixture();
        let proxies = result["proxies"].as_array().unwrap();
        let named = |name: &str| {
            proxies
                .iter()
                .find(|proxy| proxy["name"] == json!(name))
                .unwrap_or_else(|| panic!("{name} is missing"))
        };

        assert!(proxies
            .iter()
            .all(|proxy| proxy["name"] != json!("官网 https://example.com")));
        assert_eq!(named("🇬🇧 英国 01")["dialer-proxy"], json!("🇭🇰 香港 01"));
        assert_eq!(named("🏳️ 其他 02")["dialer-proxy"], json!(null));
        assert_eq!(named("🇭🇰 香港 02 | 2x")["server"], json!("hk2.example.com"));
    }

    #[test]
    fn the_extension_merges_dns_instead_of_replacing_it() {
        let dns = extension_fixture()["dns"].clone();

        assert_eq!(dns["enhanced-mode"], json!("fake-ip"));
        assert_eq!(dns["nameserver"], json!(["223.5.5.5", "119.29.29.29"]));
        assert_eq!(
            dns["nameserver-policy"]["+.example.com"],
            json!("223.5.5.5")
        );
        assert_eq!(dns["nameserver-policy"]["+.internal"], json!("system://"));
    }
}
