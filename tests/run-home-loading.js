const fs = require("fs");
const path = require("path");
const brs = require("brs");
const { Interpreter } = require("brs/lib/interpreter");

const root = path.resolve(__dirname, "..");
const interpreter = new Interpreter();
interpreter.onError(error => {
    console.error(error.toString());
    process.exitCode = 1;
});

const statements = [];
for (const file of ["components/HomeView.brs", "source/utils.brs", "tests/home-loading.brs"]) {
    let source = fs.readFileSync(path.join(root, file), "utf8");
    // brs 0.45 cannot parse Roku's `continue for`. Exclude just these two untested drawing/theme
    // helpers in memory; loading, merging, selection and tile data run without modification.
    source = source.replace(/^function (?:placeRows|themeReverse)\([^\n]*\n[\s\S]*?^end function/gm, "");
    const scanned = new brs.lexer.Lexer().scan(source, file);
    const parsed = new brs.parser.Parser().parse(scanned.tokens);
    if (scanned.errors.length || parsed.errors.length) {
        throw new Error([...scanned.errors, ...parsed.errors].map(error => error.toString()).join("\n"));
    }
    statements.push(...parsed.statements);
}
interpreter.exec(statements);
if (interpreter.errors.length) process.exitCode = 1;
