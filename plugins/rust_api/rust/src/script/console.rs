use rquickjs::function::Rest;
use rquickjs::{Ctx, Function, Object, Result, Value};
use std::cell::Cell;
use std::rc::Rc;

const LEVELS: [&str; 6] = ["log", "info", "warn", "error", "debug", "trace"];
const MAX_ARGS: usize = 32;
const MAX_LINE_BYTES: usize = 8 * 1024;
const MAX_LINES_PER_RUN: usize = 256;

/// Scripts written for other clients log while they work. Without a `console`
/// the first such call aborts the whole profile, so provide one.
pub fn install(ctx: &Ctx<'_>) -> Result<()> {
    let console = Object::new(ctx.clone())?;
    let emitted = Rc::new(Cell::new(0usize));
    for level in LEVELS {
        let count = Rc::clone(&emitted);
        let print = Function::new(ctx.clone(), move |ctx, args| {
            write(level, &count, ctx, args)
        })?;
        console.set(level, print)?;
    }
    ctx.globals().set("console", console)
}

fn write<'js>(level: &str, emitted: &Cell<usize>, ctx: Ctx<'js>, args: Rest<Value<'js>>) {
    let lines = emitted.get();
    if lines >= MAX_LINES_PER_RUN {
        return;
    }
    emitted.set(lines + 1);
    let mut line = args
        .iter()
        .take(MAX_ARGS)
        .map(|value| format(&ctx, value))
        .collect::<Vec<_>>()
        .join(" ");
    line.truncate(line.floor_char_boundary(MAX_LINE_BYTES));
    eprintln!("[script:{level}] {line}");
}

fn format<'js>(ctx: &Ctx<'js>, value: &Value<'js>) -> String {
    if let Some(text) = value.as_string() {
        return text.to_string().unwrap_or_default();
    }
    match ctx.json_stringify(value.clone()) {
        Ok(Some(json)) => json.to_string().unwrap_or_default(),
        _ => format!("{value:?}"),
    }
}
