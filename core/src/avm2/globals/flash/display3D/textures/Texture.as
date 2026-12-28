package flash.display3D.textures {
    import flash.display.BitmapData;
    import flash.events.Event;
    import flash.utils.ByteArray;
    import flash.utils.setTimeout;

    [Ruffle(Abstract)]
    public final class Texture extends TextureBase {
        [API("674")]
        public native function uploadFromBitmapData(
            source:BitmapData,
            miplevel:uint = 0
        ):void;

        [API("674")]
        public native function uploadFromByteArray(
            data:ByteArray,
            byteArrayOffset:uint,
            miplevel:uint = 0
        ):void;

        [API("674")]
        public native function uploadCompressedTextureFromByteArray(
            data:ByteArray,
            byteArrayOffset:uint,
            async:Boolean = false
        ):void;

        [Ruffle(NativeCallable)]
        private function uploadCompressedTextureAsync(
            data:ByteArray,
            byteArrayOffset:uint
        ):void {
            var self = this;
            var copiedData = new ByteArray();
            copiedData.writeBytes(data);

            // TODO: Throw the errors for invalid data that Flash Player throws during the call,
            // and dispatch an ErrorEvent for the others.
            setTimeout(function() {
                self.uploadCompressedTextureFromByteArray(copiedData, byteArrayOffset);
                self.dispatchEvent(new Event("textureReady"));
            }, 0);
        }
    }
}
