// Math grid probe (AVM1): traces the exact bits of Math functions and
// arithmetic for the input set in inputs.as (made by gen_inputs.py), plus
// formatting and parsing, a chunk per frame. Bits are extracted with exact
// power-of-two scaling because AVM1 has no ByteArray.

var P2 = [];
var t = 1;
for (var k = 0; k <= 1023; k++) { P2[k + 1074] = t; t = t * 2; }
t = 1;
for (var k = 0; k <= 1074; k++) { P2[1074 - k] = t; t = t / 2; }
function p2(k) { return P2[k + 1074]; }

var HEX = "0123456789abcdef";
function hex8(v) {
    var s = "";
    for (var i = 0; i < 8; i++) { var d = v % 16; s = HEX.charAt(d) + s; v = (v - d) / 16; }
    return s;
}
function hx(x) {
    if (isNaN(x)) return "NaN";
    var sg = 0;
    if (x < 0 || (x == 0 && 1 / x < 0)) { sg = 1; x = x * -1; }
    var E; var f;
    if (x == Infinity) { E = 2047; f = 0; }
    else if (x == 0) { E = 0; f = 0; }
    else {
        var e = 0;
        while (x >= 9007199254740992) {
            if (x >= 19342813113834066795298816) { x = x / 4294967296; e += 32; }
            else { x = x / 2; e += 1; }
        }
        while (x < 4503599627370496) {
            if (x < 1048576) { x = x * 4294967296; e -= 32; }
            else { x = x * 2; e -= 1; }
        }
        E = e + 1075;
        if (E <= 0) { f = x / p2(1 - E); E = 0; }
        else { f = x - 4503599627370496; }
    }
    var lo = f % 4294967296;
    var hi = sg * 2147483648 + E * 1048576 + (f - lo) / 4294967296;
    return hex8(hi) + hex8(lo);
}
function hv(s) {
    var v = 0;
    for (var i = 0; i < s.length; i++) v = v * 16 + HEX.indexOf(s.charAt(i));
    return v;
}
function num(s) {
    var hi = hv(s.substr(0, 8)); var lo = hv(s.substr(8, 8));
    var sg = 0;
    if (hi >= 2147483648) { sg = 1; hi -= 2147483648; }
    var E = Math.floor(hi / 1048576);
    var f = (hi - E * 1048576) * 4294967296 + lo;
    var x;
    if (E == 2047) x = (f == 0) ? Infinity : NaN;
    else if (E == 0) x = (f * p2(-52)) * p2(-1022);
    else x = (4503599627370496 + f) * p2(E - 1075);
    return sg ? x * -1 : x;
}

function unary(i) {
    var x = num(U[i]);
    trace("U " + i + " " + hx(x) + " | " + hx(Math.sqrt(x)) + " " + hx(Math.abs(x))
        + " " + hx(Math.floor(x)) + " " + hx(Math.ceil(x)) + " " + hx(Math.round(x))
        + " " + hx(Math.sin(x)) + " " + hx(Math.cos(x)) + " " + hx(Math.tan(x))
        + " " + hx(Math.asin(x)) + " " + hx(Math.acos(x)) + " " + hx(Math.atan(x))
        + " " + hx(Math.exp(x)) + " " + hx(Math.log(x)) + " " + String(x));
}
function binary(i) {
    var s = B[i];
    var x = num(s.substr(0, 16)); var y = num(s.substr(17, 16));
    trace("B " + i + " " + hx(x) + " " + hx(y) + " | " + hx(x + y) + " " + hx(x - y)
        + " " + hx(x * y) + " " + hx(x / y) + " " + hx(x % y) + " " + hx(Math.atan2(x, y))
        + " " + hx(Math.pow(x, y)) + " " + hx(Math.min(x, y)) + " " + hx(Math.max(x, y)));
}
function fmt(i) {
    var x = num(F[i]);
    trace("F " + i + " " + hx(x) + " | " + x.toString() + " " + x.toString(2) + " "
        + x.toString(16) + " " + x.toString(36));
}
function parse(i) {
    var s = P[i];
    trace("P " + i + " [" + s + "] " + hx(parseFloat(s)) + " " + hx(Number(s)));
}

var st = 0; var pos = 0;
_root.onEnterFrame = function() {
    var n = 0;
    while (n < 20) {
        if (st == 0) { if (pos >= U.length) { st++; pos = 0; continue; } unary(pos++); }
        else if (st == 1) { if (pos >= B.length) { st++; pos = 0; continue; } binary(pos++); }
        else if (st == 2) { if (pos >= F.length) { st++; pos = 0; continue; } fmt(pos++); }
        else if (st == 3) { if (pos >= P.length) { st++; pos = 0; continue; } parse(pos++); }
        else { trace("Done."); delete _root.onEnterFrame; return; }
        n++;
    }
};
