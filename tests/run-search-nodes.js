// Search reuses its key and row nodes (components/SearchView.brs). Run: node tests/run-search-nodes.js (requires brs 0.45).
const fs = require("fs");
const path = require("path");
const brs = require("brs");
const { Interpreter, defaultExecutionOptions } = require("brs/lib/interpreter");

const root = path.resolve(__dirname, "..");
let output = "";
const interpreter = new Interpreter({
    ...defaultExecutionOptions,
    stdout: { write(text) { output += text; process.stdout.write(text); } }
});
interpreter.onError(error => {
    console.error(error.toString());
    process.exitCode = 1;
});
const statements = [];
for (const file of ["source/utils.brs", "components/SearchView.brs", "tests/search-nodes.brs"]) {
    let source = fs.readFileSync(path.join(root, file), "utf8");
    // brs 0.45 cannot parse Roku's `continue for`: leave out the untested helpers that use it
    source = source.replace(/^function (?:placeRows|themeReverse)\([^\n]*\n[\s\S]*?^end function/gm, "");
    const scanned = new brs.lexer.Lexer().scan(source, file);
    const parsed = new brs.parser.Parser().parse(scanned.tokens);
    if (scanned.errors.length || parsed.errors.length) {
        throw new Error([...scanned.errors, ...parsed.errors].map(error => error.toString()).join("\n"));
    }
    statements.push(...parsed.statements);
}
interpreter.exec(statements);
if (interpreter.errors.length || !output.includes("PASS: search node reuse") || output.includes("FAIL:")) process.exitCode = 1;
