// Channel surfing, tune times, the guide in batches, low memory. Run: node tests/run-tune.js (requires brs 0.45).
const fs = require("fs");
const path = require("path");
const brs = require("brs");
const { Interpreter, defaultExecutionOptions } = require("brs/lib/interpreter");

const root = path.resolve(__dirname, "..");
const read = file => fs.readFileSync(path.join(root, file), "utf8");
// only the functions named, from a file too big (or too tied to the Roku) to load whole
const pick = (file, names) => names.map(name => {
    const found = read(file).match(new RegExp(`^(sub|function) ${name}\\([\\s\\S]*?^end \\1`, "m"));
    if (!found) throw new Error(`${file}: no ${name}`);
    return found[0];
}).join("\n\n");

let output = "";
const interpreter = new Interpreter({
    ...defaultExecutionOptions,
    stdout: { write(text) { output += text; process.stdout.write(text); } }
});
interpreter.onError(error => { console.error(error.toString()); process.exitCode = 1; });
const sources = {
    "components/MainTune.brs": read("components/MainTune.brs"),
    "source/utils.brs": read("source/utils.brs").replace(/^function (?:placeRows|themeReverse)\([^\n]*\n[\s\S]*?^end function/gm, "")
        // the tests stand in for the Roku's storage
        .replace(/^(function regRead|sub regWriteAll)\([\s\S]*?^end (function|sub)/gm, ""),
    "components/MainScene.brs": pick("components/MainScene.brs", ["applyGuide", "commitChannel", "goLast", "playChannelFeed"]),
    "components/LoadTask.brs": pick("components/LoadTask.brs", ["sendGuide"]),
    "tests/tune.brs": read("tests/tune.brs")
};
const statements = [];
for (const [file, source] of Object.entries(sources)) {
    const scanned = new brs.lexer.Lexer().scan(source, file);
    const parsed = new brs.parser.Parser().parse(scanned.tokens);
    if (scanned.errors.length || parsed.errors.length) {
        throw new Error([...scanned.errors, ...parsed.errors].map(error => error.toString()).join("\n"));
    }
    statements.push(...parsed.statements);
}
interpreter.exec(statements);
if (interpreter.errors.length || !output.includes("PASS: tuning") || output.includes("FAIL:")) process.exitCode = 1;
