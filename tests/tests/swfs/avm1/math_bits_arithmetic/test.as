// Exact results of +, -, *, / and % in AVM1.
//
// Every pair of edge values is tested, then some special pairs and random
// pairs. The extra pairs are cases where rounding the exact result to 64
// bits (or to 53 bits with an unbounded exponent) before rounding to a
// double gives a different result, as x87 arithmetic could.
//
// Flash Player 32 gives different results per platform, so each host
// checks the output recorded on its own platform:
// - output.txt: Linux x64, macOS x64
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
    return hx(x) + " " + hx(y) + " " + hx(x + y) + " " + hx(x - y) + " " + hx(x * y)
        + " " + hx(x / y) + " " + hx(x % y);
}

var xs = [
    "0000000000000000", // 0
    "8000000000000000", // -0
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
    "bff0000000000000", // -1
    "3ff8000000000000", // 1.5
    "4008000000000000", // 3
    "3fb999999999999a", // 0.1
    "7e37e43c8800759c", // 1e300
    "4340000000000000", // 2^53
    "01a56e1fc2f8f359"  // 1e-300
];
var ys = [
    "0000000000000000", // 0
    "8000000000000000", // -0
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
    "bff0000000000000", // -1
    "3ff8000000000000", // 1.5
    "4008000000000000", // 3
    "3fb999999999999a", // 0.1
    "7e37e43c8800759c", // 1e300
    "4340000000000000", // 2^53
    "01a56e1fc2f8f359"  // 1e-300
];
var pairs = [
    "3ff0891d5a2d4bcc", "3ff52f2fefa9b556", // product, 64-bit double rounding
    "3ff1ea0dd008e60f", "3ff307927f758d7d", // product, 64-bit double rounding
    "3fffbb2ac1da87e9", "3fff3e54e318ae86", // product, 64-bit double rounding
    "3ff1c8adc6081076", "3ffaa0c5192c408e", // product, 64-bit double rounding
    "3ffdcd0471555540", "3ffff44e10521c74", // product, 64-bit double rounding
    "3ff9d17bd3e8e17d", "3fff13f72f77ab78", // product, 64-bit double rounding
    "3ff70a32d15b35ea", "3ffc676ed9843110", // quotient, 64-bit double rounding
    "3ff5bb6c0a5475d4", "3ff6882de899b414", // quotient, 64-bit double rounding
    "3ff7127b062b0b8b", "3ff8828d404a4432", // quotient, 64-bit double rounding
    "3ff81e8aab7b061a", "3ff81111b851215f", // quotient, 64-bit double rounding
    "3ff2c899ee9b1b6a", "3ffe8e016edc57fa", // quotient, 64-bit double rounding
    "3ff55759cf795358", "3ffc1fcec4b18385", // quotient, 64-bit double rounding
    "3ffc4bfe1b397390", "3ff072a1db0ae49c", // quotient, 64-bit double rounding
    "3ff66d8b19dbcbaf", "3ff0573e3d2fdc74", // quotient, 64-bit double rounding
    "3ffc5a8ec987edf8", "3ff6625fb51412b4", // quotient, 64-bit double rounding
    "3ffb6ae1fe231903", "3c9fff7a21b581f9", // sum, 64-bit double rounding
    "3ff04931bb1cd95e", "3ca000a7ffc7baaa", // sum, 64-bit double rounding
    "1ed1365cf6fc5a52", "20a0e570b512ed2f", // denormal product, double rounding
    "1ede39a957c0ce18", "20a587de5f42f93a", // denormal product, double rounding
    "1edac8f125479f0d", "2077ba482c1f71d0", // denormal product, double rounding
    "1edc45b0be7015de", "20bc3bd957d1f96c", // denormal product, double rounding
    "1ed733480eca3be5", "20bd18e4cb5706ba", // denormal product, double rounding
    "1edc56257df3b2d8", "20a7309f2209b0c2", // denormal product, double rounding
    "1ed02e8276975f97", "20b8adf2eee6d218", // denormal product, double rounding
    "0170a825c8fe0f26", "41e851ab725b4435", // denormal quotient, double rounding
    "017c312a3921b925", "41d3663e8e932694"  // denormal quotient, double rounding
];

trace("x y | x+y x-y x*y x/y x%y");
for (var i = 0; i < xs.length; i++) {
    for (var j = 0; j < ys.length; j++) {
        var x = fromHex(xs[i]);
        var y = fromHex(ys[j]);
        trace(row(x, y));
    }
}
for (var p = 0; p < pairs.length; p += 2) {
    var x = fromHex(pairs[p]);
    var y = fromHex(pairs[p + 1]);
    trace(row(x, y));
}
for (var i = 0; i < 40; i++) {
    var x = uniform(-10, 10);
    var y = uniform(-10, 10);
    trace(row(x, y));
}
for (var i = 0; i < 20; i++) {
    var x = uniform(-1e+300, 1e+300);
    var y = uniform(-10000000000.0, 10000000000.0);
    trace(row(x, y));
}
for (var i = 0; i < 30; i++) {
    var x = uniform(-1000000000000000.0, 1000000000000000.0);
    var y = uniform(-1000, 1000);
    trace(row(x, y));
}

trace("Done.");
