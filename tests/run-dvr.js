// Run with: node tests/run-dvr.js (requires brs 0.45: npm install brs@0.45).
// Each suite in its own interpreter (HomeView and the scene's files define functions with the same names).
const fs = require("fs");
const path = require("path");
const brs = require("brs");
const { Interpreter } = require("brs/lib/interpreter");

const root = path.resolve(__dirname, "..");

function run(files) {
    const interpreter = new Interpreter();
    interpreter.onError(error => {
        console.error(error.toString());
        process.exitCode = 1;
    });
    const statements = [];
    for (const file of files) {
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
    if (interpreter.errors.length) process.exitCode = 1;
}

run(["components/MainDvr.brs", "source/utils.brs", "tests/dvr.brs"]);
run(["components/HomeView.brs", "source/utils.brs", "tests/recordings-screen.brs"]);
run(["components/MainAlerts.brs", "source/utils.brs", "tests/alerts.brs"]);
