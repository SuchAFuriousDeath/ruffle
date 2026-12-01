// Exact results of Math.atan2 and Math.pow in AVM1.
//
// Every pair of edge values is tested, then random pairs.
//
// Flash Player 32 gives different results per platform, so each host
// checks the output recorded on its own platform:
// - output.txt: Linux x64
// - output.macos.txt: macOS x64
// - output.windows.txt: Windows x64
// - output.windows_aarch64.txt: Windows arm64 (x86 emulation)
//
// Every value is traced as the 16 hex digits of its IEEE 754 bits, which
// are extracted with exact power-of-two scaling because AVM1 has no
// ByteArray; NaN is traced as "NaN". The inputs are a table of edge cases
// plus values from a seeded LCG, so the output is deterministic.

// Powers of two from 2^-1074 to 2^1023; doubling and halving are exact.
var P2 = [];
var t = 1;
for (var k = 0; k <= 1023; k++) {
    P2[k + 1074] = t;
    t = t * 2;
}
t = 1;
for (var k = 0; k <= 1074; k++) {
    P2[1074 - k] = t;
    t = t / 2;
}

var HEX = "0123456789abcdef";

function hex8(v) {
    var s = "";
    for (var i = 0; i < 8; i++) {
        var d = v % 16;
        s = HEX.charAt(d) + s;
        v = (v - d) / 16;
    }
    return s;
}

// The IEEE 754 bits of x as 16 hex digits, found by scaling x into
// [2^52, 2^53) with exact multiplications by powers of two.
function hx(x) {
    if (isNaN(x)) {
        return "NaN";
    }
    var sign = 0;
    if (x < 0 || (x == 0 && 1 / x < 0)) {
        sign = 1;
        x = x * -1;
    }
    var biased;
    var fraction;
    if (x == Infinity) {
        biased = 2047;
        fraction = 0;
    } else if (x == 0) {
        biased = 0;
        fraction = 0;
    } else {
        var e = 0;
        while (x >= 9007199254740992) {
            if (x >= 19342813113834066795298816) {
                x = x / 4294967296;
                e += 32;
            } else {
                x = x / 2;
                e += 1;
            }
        }
        while (x < 4503599627370496) {
            if (x < 1048576) {
                x = x * 4294967296;
                e -= 32;
            } else {
                x = x * 2;
                e -= 1;
            }
        }
        biased = e + 1075;
        if (biased <= 0) {
            fraction = x / P2[1075 - biased];
            biased = 0;
        } else {
            fraction = x - 4503599627370496;
        }
    }
    var lo = fraction % 4294967296;
    var hi = sign * 2147483648 + biased * 1048576 + (fraction - lo) / 4294967296;
    return hex8(hi) + hex8(lo);
}

function fromWords(hi, lo) {
    var sign = 0;
    if (hi >= 2147483648) {
        sign = 1;
        hi -= 2147483648;
    }
    var biased = Math.floor(hi / 1048576);
    var fraction = (hi - biased * 1048576) * 4294967296 + lo;
    var x;
    if (biased == 2047) {
        x = (fraction == 0) ? Infinity : NaN;
    } else if (biased == 0) {
        x = (fraction * P2[1074 - 52]) * P2[1074 - 1022];
    } else {
        x = (4503599627370496 + fraction) * P2[biased - 1];
    }
    return sign ? x * -1 : x;
}

function word(s) {
    var v = 0;
    for (var i = 0; i < s.length; i++) {
        v = v * 16 + HEX.indexOf(s.charAt(i));
    }
    return v;
}

function fromHex(s) {
    return fromWords(word(s.substr(0, 8)), word(s.substr(8, 8)));
}

// 32-bit LCG; every step is exact in doubles.
var seed = 20261201;
function next() {
    seed = (seed * 1664525 + 1013904223) % 4294967296;
    return seed;
}

// A uniformly distributed double with 53 random bits in [a, b).
function uniform(a, b) {
    var u = (next() * 2097152 + Math.floor(next() / 2048)) / 9007199254740992;
    return a + (b - a) * u;
}

// A random finite double, built from random bits.
function randomBits() {
    while (true) {
        var hi = next();
        var lo = next();
        if (Math.floor(hi / 1048576) % 2048 != 2047) {
            return fromWords(hi, lo);
        }
    }
}

function row(x, y) {
    return hx(x) + " " + hx(y) + " " + hx(Math.atan2(x, y)) + " " + hx(Math.pow(x, y));
}

var xs = [
    "0000000000000000", // 0
    "0000000000000001", // smallest denormal
    "8000000000000001", // -smallest denormal
    "0010000000000000", // smallest normal
    "8010000000000000", // -smallest normal
    "000fffffffffffff", // largest denormal
    "7fefffffffffffff", // MAX_VALUE
    "ffefffffffffffff", // -MAX_VALUE
    "7ff0000000000000", // Infinity
    "fff0000000000000", // -Infinity
    "7ff8000000000000", // NaN
    "3fe0000000000000", // 0.5
    "bfe0000000000000", // -0.5
    "3ff0000000000000", // 1
    "bff0000000000000", // -1
    "4000000000000000", // 2
    "c000000000000000", // -2
    "4024000000000000", // 10
    "4005bf0a8b145769", // e
    "3ff000001ad7f29b", // 1.0000001
    "c020000000000000", // -8
    "3fb999999999999a"  // 0.1
];
var ys = [
    "0000000000000000", // 0
    "0000000000000001", // smallest denormal
    "8000000000000001", // -smallest denormal
    "0010000000000000", // smallest normal
    "8010000000000000", // -smallest normal
    "000fffffffffffff", // largest denormal
    "7fefffffffffffff", // MAX_VALUE
    "ffefffffffffffff", // -MAX_VALUE
    "7ff0000000000000", // Infinity
    "fff0000000000000", // -Infinity
    "7ff8000000000000", // NaN
    "3fe0000000000000", // 0.5
    "bfe0000000000000", // -0.5
    "3fd5555555555555", // 1/3
    "3ff0000000000000", // 1
    "bff0000000000000", // -1
    "4000000000000000", // 2
    "c000000000000000", // -2
    "4008000000000000", // 3
    "c008000000000000", // -3
    "4024000000000000", // 10
    "c024000000000000", // -10
    "4059000000000000", // 100
    "408ff80000000000", // 1023
    "4090000000000000", // 1024
    "c090c80000000000", // -1074
    "4004000000000000", // 2.5
    "404a400000000000"  // 52.5
];

trace("x y | atan2(x,y) pow(x,y)");
for (var i = 0; i < xs.length; i++) {
    for (var j = 0; j < ys.length; j++) {
        var x = fromHex(xs[i]);
        var y = fromHex(ys[j]);
        trace(row(x, y));
    }
}
for (var i = 0; i < 40; i++) {
    var x = uniform(0, 100);
    var y = uniform(-20, 20);
    trace(row(x, y));
}
for (var i = 0; i < 40; i++) {
    var x = uniform(-10, 10);
    var y = uniform(-10, 10);
    trace(row(x, y));
}

trace("Done.");
