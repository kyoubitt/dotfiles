//! Colours for code in the previews. It only knows what most languages share: comments, strings,
//! numbers, names and a list of common keywords. Anything it cannot tell stays in the text colour.
use std::ops::Range;
use std::path::Path;

use eframe::egui::{Color32, FontId, TextFormat, text::LayoutJob};

use super::material::lerp_color;
use super::theme::{SerpantinumTheme, contrast};

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Part {
    Comment,
    Text,
    Number,
    Keyword,
    Type,
    Call,
    Property,
}

struct Language {
    line: &'static [&'static str],
    block: Option<(&'static str, &'static str)>,
    /// `name:` or `name =` names a property.
    property: Option<char>,
    quotes: &'static [char],
}

fn language(path: &Path) -> Option<Language> {
    let name = path.file_name()?.to_string_lossy().to_lowercase();
    let ext = path.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    let c = |property| Language { line: &["//"], block: Some(("/*", "*/")), property, quotes: &['"', '\'', '`'] };
    let hash = |property| Language { line: &["#"], block: None, property, quotes: &['"', '\''] };
    Some(match ext.as_str() {
        "qml" | "js" | "mjs" | "cjs" | "ts" | "tsx" | "jsx" | "json" | "jsonc" | "json5" => c(Some(':')),
        "rs" | "c" | "h" | "cc" | "cpp" | "cxx" | "hpp" | "java" | "go" | "kt" | "swift" | "cs" | "php" | "zig" | "dart" | "scala" | "kdl" | "glsl" | "frag" | "vert" | "wgsl" => c(None),
        "css" | "scss" | "less" => Language { line: if ext == "css" { &[] } else { &["//"] }, ..c(Some(':')) },
        "yaml" | "yml" => hash(Some(':')),
        "toml" | "conf" | "cfg" | "ini" | "desktop" | "service" | "properties" => Language { line: &["#", ";"], ..hash(Some('=')) },
        "py" | "rb" | "pl" | "sh" | "bash" | "zsh" | "fish" | "nix" | "r" | "mk" | "cmake" | "ps1" | "nu" => hash(None),
        "lua" | "sql" | "hs" => Language { line: &["--"], ..hash(None) },
        "html" | "htm" | "xml" | "svg" | "vue" | "svelte" => Language { line: &[], block: Some(("<!--", "-->")), property: Some('='), quotes: &['"'] },
        _ if matches!(name.as_str(), "makefile" | "dockerfile" | "justfile" | "pkgbuild" | ".bashrc" | ".zshrc" | ".profile" | ".gitignore") => hash(None),
        _ => return None,
    })
}

const KEYWORDS: &[&str] = &[
    "abstract", "and", "as", "async", "await", "break", "case", "catch", "class", "const", "continue", "crate", "def", "default", "defer", "del", "do", "done", "elif", "else", "end", "enum", "esac", "except",
    "export", "extends", "extern", "false", "fi", "final", "finally", "fn", "for", "foreach", "from", "func", "function", "global", "goto", "if", "impl", "implements", "import", "in", "instanceof", "interface",
    "is", "lambda", "let", "local", "loop", "match", "mod", "move", "mut", "namespace", "new", "nil", "None", "not", "null", "or", "package", "pass", "private", "property", "protected", "pub", "public", "raise",
    "readonly", "ref", "required", "return", "self", "Self", "signal", "static", "struct", "super", "switch", "then", "this", "throw", "trait", "true", "True", "False", "try", "type", "typedef", "typeof", "undefined",
    "union", "unsafe", "use", "using", "var", "virtual", "void", "where", "while", "with", "yield",
];

/// The coloured parts of a file, in order and never over each other. Empty for what is not code.
pub fn parts(text: &str, path: &Path) -> Vec<(Range<usize>, Part)> {
    let Some(lang) = language(path) else { return Vec::new() };
    let mut out = Vec::new();
    let mut at = 0;
    while let Some(c) = text[at..].chars().next() {
        let rest = &text[at..];
        let before = text[..at].chars().next_back();
        let line_end = rest.find('\n').unwrap_or(rest.len());
        let (len, part) = if let Some((_, close)) = lang.block.filter(|(open, _)| rest.starts_with(open)) {
            (rest.find(close).map_or(rest.len(), |n| n + close.len()), Some(Part::Comment))
        // `$#` and `a#b` are no comments, and neither is the `//` of an address
        } else if lang.line.iter().any(|l| rest.starts_with(l)) && before.is_none_or(|b| b.is_whitespace() || (c == '/' && b != ':')) {
            (line_end, Some(Part::Comment))
        } else if lang.quotes.contains(&c) {
            match closing(rest, c, if c == '`' { rest.len() } else { line_end }) {
                Some(len) => {
                    let named = lang.property == Some(':') && rest[len..].trim_start_matches(' ').starts_with(':');
                    (len, Some(if named { Part::Property } else { Part::Text }))
                }
                // An apostrophe, or a lifetime
                None => (c.len_utf8(), None),
            }
        } else if c.is_ascii_digit() {
            (rest.find(|c: char| !c.is_ascii_alphanumeric() && c != '.' && c != '_').unwrap_or(rest.len()), Some(Part::Number))
        } else if c.is_alphabetic() || c == '_' {
            let len = rest.find(|c: char| !c.is_alphanumeric() && c != '_').unwrap_or(rest.len());
            let (word, after) = (&rest[..len], rest[len..].trim_start_matches(' '));
            let part = if KEYWORDS.contains(&word) {
                Some(Part::Keyword)
            } else if after.starts_with('(') {
                Some(Part::Call)
            } else if lang.property.is_some_and(|p| after.starts_with(p) && !after[1..].starts_with(p)) {
                Some(Part::Property)
            } else {
                c.is_uppercase().then_some(Part::Type)
            };
            (len, part)
        } else {
            (c.len_utf8(), None)
        };
        if let Some(part) = part {
            out.push((at..at + len, part));
        }
        at += len;
    }
    out
}

/// The length of the text in quotes that `rest` starts with, when it is closed before `end`.
fn closing(rest: &str, quote: char, end: usize) -> Option<usize> {
    let mut escaped = false;
    for (i, c) in rest[..end].char_indices().skip(1) {
        match c {
            _ if escaped => escaped = false,
            '\\' => escaped = true,
            c if c == quote => return Some(i + c.len_utf8()),
            _ => {}
        }
    }
    None
}

/// The colours of the parts: the wallpaper's where that colours the app.
#[derive(Clone, Copy)]
pub struct Inks {
    ansi: [Color32; 16],
    text: Color32,
    faint: Color32,
    accent: Color32,
}

impl Inks {
    pub fn new(theme: &SerpantinumTheme, ansi: [Color32; 16]) -> Self {
        // Glass lets light patches of a wallpaper through, so these stand out more than a terminal's do
        let back = theme.base.to_opaque();
        let clear = |c: Color32| (0..=20).map(|step| lerp_color(c, theme.text, step as f32 * 0.05)).find(|c| contrast(*c, back) >= 7.5).unwrap_or(theme.text);
        Self { ansi: ansi.map(clear), text: theme.text, faint: theme.subtext1, accent: clear(theme.mauve) }
    }

    fn of(&self, part: Part) -> Color32 {
        match part {
            Part::Comment => self.faint,
            Part::Text => self.ansi[2],
            Part::Number => self.ansi[1],
            Part::Keyword => self.accent,
            Part::Type => self.ansi[3],
            Part::Call => self.ansi[5],
            Part::Property => self.ansi[6],
        }
    }
}

/// The part `within` of a text, coloured.
pub fn job(text: &str, parts: &[(Range<usize>, Part)], within: Range<usize>, inks: &Inks, font: &FontId) -> LayoutJob {
    let mut job = LayoutJob::default();
    let mut add = |range: Range<usize>, color| {
        if !range.is_empty() {
            job.append(&text[range], 0.0, TextFormat::simple(font.clone(), color));
        }
    };
    let mut at = within.start;
    let first = parts.partition_point(|(r, _)| r.end <= within.start);
    for (range, part) in parts[first..].iter().take_while(|(r, _)| r.start < within.end) {
        let (start, end) = (range.start.max(at), range.end.min(within.end));
        add(at..start, inks.text);
        add(start..end, inks.of(*part));
        at = end;
    }
    add(at..within.end, inks.text);
    job
}

#[cfg(test)]
mod tests {
    use super::*;

    fn found<'a>(text: &'a str, name: &str) -> Vec<(&'a str, Part)> {
        parts(text, Path::new(name)).into_iter().map(|(r, p)| (&text[r], p)).collect()
    }

    #[test]
    fn code_is_told_apart() {
        use Part::*;
        assert_eq!(
            found("import QtQuick\n// don't\nItem {\n  property real step: 0.02\n  text: \"a // b\"\n  onX: go(1)\n}", "A.qml"),
            [("import", Keyword), ("QtQuick", Type), ("// don't", Comment), ("Item", Type), ("property", Keyword), ("step", Property), ("0.02", Number), ("text", Property), ("\"a // b\"", Text), ("onX", Property), ("go", Call), ("1", Number)]
        );
        assert_eq!(found("fn a<'b>() { /* x\ny */ }", "a.rs"), [("fn", Keyword), ("/* x\ny */", Comment)].to_vec());
        assert_eq!(found("echo $# \"é\\\"\" # hé", "a.sh"), [("\"é\\\"\"", Text), ("# hé", Comment)]);
        assert_eq!(found("{\"a\": \"b\"}", "a.json"), [("\"a\"", Property), ("\"b\"", Text)]);
        // Prose is left alone, and so is what is not closed
        assert!(found("It's Monday, isn't it", "a.txt").is_empty());
        assert_eq!(found("/* never closed é", "a.c").len(), 1);
    }

    #[test]
    fn nothing_is_lost_in_colouring() {
        let text = "let é = 'ü'; // ß\n\n\"open\nx = 12";
        let parts = parts(text, Path::new("a.rs"));
        let inks = Inks::new(&SerpantinumTheme::default(), [Color32::RED; 16]);
        let font = FontId::monospace(12.0);
        assert_eq!(job(text, &parts, 0..text.len(), &inks, &font).text, text);
        let mut at = 0;
        for line in text.split('\n') {
            assert_eq!(job(text, &parts, at..at + line.len(), &inks, &font).text, line);
            at += line.len() + 1;
        }
    }
}
