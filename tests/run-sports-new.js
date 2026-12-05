// The NEW tag rule (upNew) in both Sports & Events layouts. Run: node tests/run-sports-new.js
const fs = require("fs");
const path = require("path");
const brs = require("brs");
const { Interpreter } = require("brs/lib/interpreter");

const root = path.resolve(__dirname, "..");
for (const view of ["components/SportsView.brs", "components/SportsViewEnhanced.brs"]) {
    const interpreter = new Interpreter();
    interpreter.onError(error => {
        console.error(view, error.toString());
        process.exitCode = 1;
    });
    const statements = [];
    // only the helpers upNew needs, so the drawing code (and syntax brs can't parse) stays out
    const src = fs.readFileSync(path.join(root, view), "utf8");
    const pick = (name) => {
        const re = new RegExp(`^function ${name}\\([^\\n]*\\n[\\s\\S]*?^end function`, "m");
        const f = src.match(re);
        if (!f) throw new Error(`${view}: no ${name}`);
        return f[0];
    };
    const names = ["upNew", "intv", "strv"].concat(src.includes("function kindOf(") ? ["kindOf", "kindOfRow", "isGame"] : []);
    const source = names.map(pick).join("\n") + "\n" + fs.readFileSync(path.join(root, "tests/sports-new.brs"), "utf8");
    const scanned = new brs.lexer.Lexer().scan(source, view);
    const parsed = new brs.parser.Parser().parse(scanned.tokens);
    if (scanned.errors.length || parsed.errors.length) {
        throw new Error([...scanned.errors, ...parsed.errors].map(error => error.toString()).join("\n"));
    }
    statements.push(...parsed.statements);
    process.stdout.write(view + ": ");
    interpreter.exec(statements);
    if (interpreter.errors.length) process.exitCode = 1;
}
