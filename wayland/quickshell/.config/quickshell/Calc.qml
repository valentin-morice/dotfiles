pragma Singleton

// The launcher's calculator: a small arithmetic parser (no eval), so typing
// "2*19" or "=sqrt(2)" in $mod+d shows the result as the top row.
//
//   + - * / % ^ (power, right-associative), × ÷, parentheses, unary minus,
//   decimals with . or , (French keyboards), constants pi e, functions
//   sqrt abs round floor ceil ln log sin cos tan (radians).
//
// result(query) returns the formatted answer, or "" when the query isn't a
// calculation: it must start with "=", or contain a digit AND an operator, so
// app names like "7zip" or "2048" never turn into sums.

import QtQuick
import Quickshell

Singleton {
    readonly property var fns: ({
        sqrt: Math.sqrt, abs: Math.abs, round: Math.round, floor: Math.floor, ceil: Math.ceil,
        ln: Math.log, log: Math.log10, sin: Math.sin, cos: Math.cos, tan: Math.tan,
    })
    readonly property var consts: ({ pi: Math.PI, e: Math.E })

    function result(query) {
        let q = query.trim();
        const forced = q.startsWith("=");
        if (forced) q = q.slice(1);
        if (q === "") return "";
        if (!forced && !(/\d/.test(q) && /[-+*\/%^×÷()]/.test(q))) return "";
        const v = evaluate(q);
        if (v === null || !isFinite(v)) return "";
        // 12 significant digits hides float noise (0.1+0.2 -> 0.3).
        return String(parseFloat(v.toPrecision(12)));
    }

    // Recursive descent over a token list; null on any syntax error.
    function evaluate(src) {
        const toks = src.toLowerCase().replace(/×/g, "*").replace(/÷/g, "/")
            .match(/\d+(?:[.,]\d+)?|[.,]\d+|[a-z]+|[-+*\/%^()]|\S/g);
        if (!toks) return null;
        let i = 0;
        const peek = () => toks[i];
        const next = () => toks[i++];

        function primary() {
            const t = next();
            if (t === undefined) throw 0;
            if (/^[\d.,]/.test(t)) return parseFloat(t.replace(",", "."));
            if (t === "(") { const v = expr(); if (next() !== ")") throw 0; return v; }
            if (t in consts) return consts[t];
            if (t in fns) {
                if (next() !== "(") throw 0;
                const v = expr();
                if (next() !== ")") throw 0;
                return fns[t](v);
            }
            throw 0;
        }
        function unary() {
            if (peek() === "-") { next(); return -unary(); }
            if (peek() === "+") { next(); return unary(); }
            return power();
        }
        function power() {
            const base = primary();
            if (peek() === "^") { next(); return Math.pow(base, unary()); }
            return base;
        }
        function term() {
            let v = unary();
            while (peek() === "*" || peek() === "/" || peek() === "%") {
                const op = next(), r = unary();
                v = op === "*" ? v * r : op === "/" ? v / r : v % r;
            }
            return v;
        }
        function expr() {
            let v = term();
            while (peek() === "+" || peek() === "-") {
                const op = next(), r = term();
                v = op === "+" ? v + r : v - r;
            }
            return v;
        }

        try {
            const v = expr();
            return i === toks.length ? v : null;
        } catch (e) {
            return null;
        }
    }
}
