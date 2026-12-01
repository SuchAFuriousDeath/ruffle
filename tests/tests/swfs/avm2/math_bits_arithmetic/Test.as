// Exact results of +, -, *, /, Math.min and Math.max.
//
// Every pair of edge values is tested, then some special pairs and random
// pairs. The extra pairs are cases where rounding the exact result to 64
// bits (or to 53 bits with an unbounded exponent) before rounding to a
// double gives a different result, as x87 arithmetic could.
//
// Every value is traced as the 16 hex digits of its IEEE 754 bits (from
// ByteArray.writeDouble), so a difference in the last bit shows; NaN is
// traced as "NaN" because its payload isn't the subject. The inputs are a
// table of edge cases plus values from a seeded LCG, so the output is
// deterministic.
//
// Flash Player 32 gives the same output on Linux x64, macOS x64, Windows x64
// and Windows arm64 (x86 emulation), so there is one output file for
// every host.
package {
    import flash.display.Sprite;
    import flash.utils.ByteArray;

    public class Test extends Sprite {
        private var bytes:ByteArray = new ByteArray();
        private var seed:Number = 20261201;

        public function Test() {
            var xs:Array = [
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
                "01a56e1fc2f8f359", // 1e-300
            ];
            var ys:Array = [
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
                "01a56e1fc2f8f359", // 1e-300
            ];
            var pairs:Array = [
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
                "017c312a3921b925", "41d3663e8e932694", // denormal quotient, double rounding
            ];

            trace("x y | x+y x-y x*y x/y min max");
            var x:Number;
            var y:Number;
            for each (var sx:String in xs) {
                for each (var sy:String in ys) {
                    x = fromHex(sx);
                    y = fromHex(sy);
                    trace(row(x, y));
                }
            }

            for (var p:int = 0; p < pairs.length; p += 2) {
                x = fromHex(pairs[p]);
                y = fromHex(pairs[p + 1]);
                trace(row(x, y));
            }

            var i:int;
            for (i = 0; i < 40; i++) {
                x = uniform(-10, 10);
                y = uniform(-10, 10);
                trace(row(x, y));
            }

            for (i = 0; i < 20; i++) {
                x = uniform(-1e+300, 1e+300);
                y = uniform(-10000000000.0, 10000000000.0);
                trace(row(x, y));
            }
            trace("Done.");
        }

        private function hex8(v:uint):String {
            var s:String = v.toString(16);
            while (s.length < 8) {
                s = "0" + s;
            }

            return s;
        }

        private function hx(x:Number):String {
            if (isNaN(x)) {
                return "NaN";
            }

            bytes.position = 0;
            bytes.writeDouble(x);
            bytes.position = 0;
            var hi:uint = bytes.readUnsignedInt();

            return hex8(hi) + hex8(bytes.readUnsignedInt());
        }

        private function fromBits(hi:uint, lo:uint):Number {
            bytes.position = 0;
            bytes.writeUnsignedInt(hi);
            bytes.writeUnsignedInt(lo);
            bytes.position = 0;

            return bytes.readDouble();
        }

        private function fromHex(s:String):Number {
            return fromBits(uint(parseInt(s.substr(0, 8), 16)), uint(parseInt(s.substr(8, 8), 16)));
        }

        // 32-bit LCG; every step is exact in doubles.
        private function next():Number {
            seed = (seed * 1664525 + 1013904223) % 4294967296;

            return seed;
        }

        // A uniformly distributed double with 53 random bits in [a, b).
        private function uniform(a:Number, b:Number):Number {
            var u:Number = (next() * 2097152 + Math.floor(next() / 2048)) / 9007199254740992;

            return a + (b - a) * u;
        }

        // A random finite double, built from random bits.
        private function randomBits():Number {
            while (true) {
                var hi:uint = uint(next());
                var lo:uint = uint(next());
                if (((hi >>> 20) & 0x7ff) != 0x7ff) {
                    return fromBits(hi, lo);
                }
            }

            return 0;
        }

        private function row(x:Number, y:Number):String {
            return hx(x) + " " + hx(y) + " " + hx(x + y) + " " + hx(x - y) + " " + hx(x * y)
                + " " + hx(x / y) + " " + hx(Math.min(x, y)) + " " + hx(Math.max(x, y));
        }
    }
}
