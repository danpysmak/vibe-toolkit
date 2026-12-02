// Runs the original "Convert EN RU" JavaScript (copied verbatim from the Automator workflow) on
// curated + random strings and writes test/cases.lua for test.lua to compare against.
// Each case: input, what the original returns, and what it returns with only the Ё fix applied.
const fs = require("fs");
const path = require("path");

const src = fs.readFileSync(path.join(__dirname, "original-convert-en-ru.js"), "utf8");
const original = new Function(src + "\nreturn run;")();
// The one intended change: Latin Ë (U+00CB) → Cyrillic Ё (U+0401) in both tables.
const fixedSrc = src.split("\u00CB").join("\u0401");
if (fixedSrc === src) throw new Error("expected a Latin Ë in the original tables");
const fixed = new Function(fixedSrc + "\nreturn run;")();

const curated = [
  "ghbdtn", "руддщ", "Ghbdtn, rfr ltkf?", "Руддщ, рщц фку нщг&", "ghbdtn vbh", "hello",
  "привет", "", " ", "12345", "   ", "...", "!!!", "ghbdtn 123 vbh!", "`~", "ёЁ", "Ë", "~",
  "\"quoted\"", "Э", "@#$%^&*()", "№;:?", "[]{}", "хъХЪ", "line1\nline2", "tab\there",
  "ghbdtn\n", "emoji 😀 ntrcn", "ПРИВЕТ", "GHBDTN", "a.b,c/d", "ф.и,с/в", "'single'",
  "\\|/", "mixed руддщ world", "world руддщ", "¿¡", "café", "ÆØÅ", "1. ghbdtn", "1. руддщ",
];

// Deterministic random strings over both layouts' characters plus some extras.
const pool = Array.from(new Set(
  "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" +
  "фисвуапршолдьтщзйкыегмцчняФИСВУАПРШОЛДЬТЩЗЙКЫЕГМЦЧНЯ" +
  " ,./<>?`~;:'\"[]{}@#$^&\\|бюБЮёЁËжЖэЭхХъЪ№0123456789!%*()-_=+\n\tñé😀"
));
let seed = 42;
const rnd = (n) => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n; };
const random = [];
for (let i = 0; i < 3000; i++) {
  let s = "";
  const len = 1 + rnd(24);
  for (let j = 0; j < len; j++) s += pool[rnd(pool.length)];
  random.push(s);
}

// Lua string literal from UTF-8 bytes, so nothing needs escaping by hand.
const lua = (s) => '"' + Array.from(Buffer.from(s, "utf8"), (b) => "\\" + b).join("") + '"';
const lines = [...curated, ...random].map((s) =>
  `  { ${lua(s)}, ${lua(String(original(s)))}, ${lua(String(fixed(s)))} },`);
fs.writeFileSync(path.join(__dirname, "cases.lua"), "return {\n" + lines.join("\n") + "\n}\n");
console.log(`cases.lua: ${lines.length} cases`);
