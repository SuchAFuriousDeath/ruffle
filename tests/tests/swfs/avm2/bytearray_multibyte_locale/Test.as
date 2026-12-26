package {
    import flash.display.MovieClip;
    import flash.utils.ByteArray;

    public class Test extends MovieClip {
        private static const CHARSETS:Array = ["", "unknown", "shift_jis", "latin9", "x-euc"];

        private static const TEXTS:Array = ["abc", "日本語", "中文", "한국어", "€"];

        private static const BYTES:Array = [
            [0xD6, 0xD0, 0xCE, 0xC4],
            [0xA4, 0xA4],
            [0xB0, 0xA1, 0xB2, 0xA8],
            [0xC3, 0xA9]
        ];

        public function Test() {
            for each (var charset:String in CHARSETS) {
                trace("// charset: \"" + charset + "\"");

                for each (var text:String in TEXTS) {
                    testWrite(text, charset);
                }

                for each (var bytes:Array in BYTES) {
                    testRead(bytes, charset);
                }
            }

            trace("// Done");
        }

        private function testWrite(text:String, charset:String):void {
            var bytes:ByteArray = new ByteArray();
            bytes.writeMultiByte(text, charset);

            var list:Array = [];

            for (var i:int = 0; i < bytes.length; i++) {
                list.push(bytes[i].toString(16));
            }

            trace("write " + escape(text) + ": " + list.join(" "));
        }

        private function testRead(values:Array, charset:String):void {
            var bytes:ByteArray = new ByteArray();
            var list:Array = [];

            for each (var value:int in values) {
                bytes.writeByte(value);
                list.push(value.toString(16));
            }

            bytes.position = 0;

            trace("read " + list.join(" ") + ": " + escape(bytes.readMultiByte(bytes.length, charset)));
        }
    }
}
