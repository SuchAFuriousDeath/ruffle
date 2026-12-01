// Exact results of Math.exp and Math.log.
//
// Edge values (including the exp overflow and underflow limits) first,
// then random values.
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
            var edges:Array = [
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
                "3ff8000000000000", // 1.5
                "bff8000000000000", // -1.5
                "4004000000000000", // 2.5
                "c004000000000000", // -2.5
                "3fdfffffffffffff", // largest double below 0.5
                "bfdfffffffffffff", // -largest double below 0.5
                "3fe0000000000001", // smallest double above 0.5
                "3ff0000000000000", // 1
                "bff0000000000000", // -1
                "3fefffffffffffff", // largest double below 1
                "3ff0000000000001", // smallest double above 1
                "bfefffffffffffff", // -largest double below 1
                "40862e42fefa39ef", // largest exp argument
                "40862e42fefa39f0", // smallest exp overflow
                "4086300000000000", // 710
                "c0874910d52d3051", // smallest exp argument
                "c0874910d52d3052", // exp underflow
                "c086233333333333", // -708.4
                "3ddb7cdfd9d7bdbb", // 1e-10
                "4000000000000000", // 2
                "4024000000000000", // 10
                "3fe6666666666666", // 0.7
                "bfe6666666666666", // -0.7
                "3fb999999999999a", // 0.1
                "3fd5555555555555", // 1/3
                "bfe5555555555555", // -2/3
                "4005bf0a8b145769", // e
                "3fe6a09e667f3bcd", // sqrt(0.5)
                "3fefffffca501acb", // 0.9999999
                "3e45798ee2308c3a", // 1e-8
                "01a56e1fc2f8f359", // 1e-300
                "81a56e1fc2f8f359", // -1e-300
                "7e37e43c8800759c", // 1e300
                "4059000000000000", // 100
                "40c81cd6c8b43958", // 12345.678
            ];

            trace("x | exp log");
            var x:Number;
            for each (var s:String in edges) {
                x = fromHex(s);
                trace(row(x));
            }

            var i:int;
            for (i = 0; i < 40; i++) {
                x = uniform(-10, 10);
                trace(row(x));
            }

            for (i = 0; i < 40; i++) {
                x = uniform(0, 1000);
                trace(row(x));
            }

            for (i = 0; i < 20; i++) {
                x = uniform(-745, 710);
                trace(row(x));
            }

            for (i = 0; i < 30; i++) {
                x = randomBits();
                trace(row(x));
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

        private function row(x:Number):String {
            return hx(x) + " " + hx(Math.exp(x)) + " " + hx(Math.log(x));
        }
    }
}
