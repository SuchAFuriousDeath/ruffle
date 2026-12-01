// Exact results of Math.pow.
//
// Every pair of an edge base and an edge exponent is tested (including
// the special cases with NaN, Infinity and +-1), then random pairs.
//
// Every value is traced as the 16 hex digits of its IEEE 754 bits (from
// ByteArray.writeDouble), so a difference in the last bit shows; NaN is
// traced as "NaN" because its payload isn't the subject. The inputs are a
// table of edge cases plus values from a seeded LCG, so the output is
// deterministic.
//
// Flash Player 32 gives different results per platform, so each host
// checks the output recorded on its own platform:
// - output.txt: Linux x64
// - output.macos.txt: macOS x64
// - output.windows.txt: Windows x64
// - output.windows_aarch64.txt: Windows arm64 (x86 emulation)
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
                "bfe0000000000000", // -0.5
                "3ff0000000000000", // 1
                "bff0000000000000", // -1
                "4000000000000000", // 2
                "c000000000000000", // -2
                "4024000000000000", // 10
                "4005bf0a8b145769", // e
                "3ff000001ad7f29b", // 1.0000001
                "c020000000000000", // -8
                "3fb999999999999a", // 0.1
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
                "404a400000000000", // 52.5
            ];

            trace("x y | pow(x,y)");
            var x:Number;
            var y:Number;
            for each (var sx:String in xs) {
                for each (var sy:String in ys) {
                    x = fromHex(sx);
                    y = fromHex(sy);
                    trace(row(x, y));
                }
            }

            var i:int;
            for (i = 0; i < 40; i++) {
                x = uniform(0, 100);
                y = uniform(-20, 20);
                trace(row(x, y));
            }

            for (i = 0; i < 40; i++) {
                x = uniform(0, 2);
                y = uniform(-1000, 1000);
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
            return hx(x) + " " + hx(y) + " " + hx(Math.pow(x, y));
        }
    }
}
