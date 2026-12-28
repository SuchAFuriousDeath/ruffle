package {
import flash.display.Sprite;
import flash.display.Stage3D;
import flash.display3D.Context3D;
import flash.display3D.Context3DTextureFormat;
import flash.display3D.textures.CubeTexture;
import flash.display3D.textures.Texture;
import flash.events.Event;
import flash.utils.ByteArray;

public class Test extends Sprite {
    private static const RGB888:int = 0;
    private static const RGBA8888:int = 1;
    private static const COMPRESSED:int = 2;
    private static const RAW_COMPRESSED:int = 3;
    private static const COMPRESSED_ALPHA:int = 4;
    private static const RAW_COMPRESSED_ALPHA:int = 5;
    private static const COMPRESSED_LOSSY:int = 0xc;
    private static const COMPRESSED_LOSSY_ALPHA:int = 0xd;

    // Context3DTextureFormat.COMPRESSED_ALPHA needs SWF 17 or newer.
    private static const COMPRESSED_ALPHA_TEXTURE:String = "compressedAlpha";

    private static const RECORDS_PER_MIP:Object = {
        0: 1, 1: 1, 2: 11, 3: 4, 4: 16, 5: 4, 0xc: 12, 0xd: 17
    };

    private var context:Context3D;

    public function Test() {
        var stage3D:Stage3D = stage.stage3Ds[0];
        stage3D.addEventListener(Event.CONTEXT3D_CREATE, onContextCreated);
        stage3D.requestContext3D();
    }

    private function onContextCreated(event:Event):void {
        context = Stage3D(event.target).context3D;
        context.configureBackBuffer(64, 64, 0, false);

        testReservedMipCount();
        testCutData();
        testFormats();
        testWrongSizes();
        testCubeTextures();
        trace("// Done");
    }

    // The reserved bytes can contain a mip count too. The first record of the
    // second mip is longer than the data.
    private function testReservedMipCount():void {
        trace("// Mip count in the reserved bytes, invalid second mip");
        for each (var reservedMipCount:int in [0, 1, 2, 3]) {
            var records:ByteArray = emptyRecords(RECORDS_PER_MIP[COMPRESSED_LOSSY_ALPHA]);
            records.writeUnsignedInt(1000);
            records.writeUnsignedInt(0);
            upload("reserved mip count " + reservedMipCount, COMPRESSED_ALPHA_TEXTURE, 4,
                atf(COMPRESSED_LOSSY_ALPHA, 2, records, reservedMipCount));
        }
    }

    private function testCutData():void {
        trace("// Data that ends inside of the first mip");
        for each (var count:int in [0, 1, 4, 16]) {
            upload(count + " records", COMPRESSED_ALPHA_TEXTURE, 4,
                atf(COMPRESSED_LOSSY_ALPHA, 1, emptyRecords(count)));
        }

        for each (var dataLength:int in [0, 1, 999]) {
            var records:ByteArray = emptyRecords(1);
            records.writeUnsignedInt(1000);
            records.length += dataLength;
            upload("record length 1000, " + dataLength + " bytes", COMPRESSED_ALPHA_TEXTURE, 4,
                atf(COMPRESSED_LOSSY_ALPHA, 1, records));
        }
    }

    private function testFormats():void {
        trace("// Formats");
        for each (var format:int in [
            COMPRESSED, RAW_COMPRESSED, COMPRESSED_ALPHA, RAW_COMPRESSED_ALPHA,
            COMPRESSED_LOSSY, COMPRESSED_LOSSY_ALPHA
        ]) {
            upload("format " + format, Context3DTextureFormat.BGRA, 4, emptyAtf(format));
        }

        for each (format in [
            RGB888, RGBA8888, COMPRESSED, RAW_COMPRESSED, COMPRESSED_LOSSY,
            COMPRESSED_LOSSY_ALPHA
        ]) {
            upload("format " + format, COMPRESSED_ALPHA_TEXTURE, 4, emptyAtf(format));
        }
    }

    private function testWrongSizes():void {
        trace("// Formats, the texture is bigger than the ATF file");
        for each (var format:int in [
            RGBA8888, RAW_COMPRESSED, RAW_COMPRESSED_ALPHA, COMPRESSED_LOSSY_ALPHA
        ]) {
            upload("format " + format, Context3DTextureFormat.BGRA, 8, emptyAtf(format));
            upload("format " + format, COMPRESSED_ALPHA_TEXTURE, 8, emptyAtf(format));
        }
    }

    private function testCubeTextures():void {
        trace("// Cube textures");
        for each (var size:int in [4, 8]) {
            upload("cube file", Context3DTextureFormat.BGRA, size, emptyAtf(RGBA8888 | 0x80));
            uploadCube("2D file", size, emptyAtf(RGBA8888));
            uploadCube("cube file, format " + RAW_COMPRESSED, size, emptyAtf(RAW_COMPRESSED | 0x80));
        }
    }

    private function upload(name:String, textureFormat:String, size:int, data:ByteArray):void {
        var texture:Texture = context.createTexture(size, size, textureFormat, false);
        name += " to " + textureFormat + " " + size + "x" + size;
        try {
            texture.uploadCompressedTextureFromByteArray(data, 0);
            trace(name + ": no error");
        } catch (e:Error) {
            traceError(name, e);
        }
        texture.dispose();
    }

    private function uploadCube(name:String, size:int, data:ByteArray):void {
        var texture:CubeTexture = context.createCubeTexture(size, Context3DTextureFormat.BGRA, false);
        name += " to cube " + size + "x" + size;
        try {
            texture.uploadCompressedTextureFromByteArray(data, 0);
            trace(name + ": no error");
        } catch (e:Error) {
            traceError(name, e);
        }
        texture.dispose();
    }

    private static function traceError(name:String, e:Error):void {
        trace(name + ": " + Object(e).constructor);
        trace(e.getStackTrace());
    }

    // A file with one mip and empty records. The highest bit of the format marks a cube texture.
    private static function emptyAtf(format:int):ByteArray {
        var faces:int = format & 0x80 ? 6 : 1;

        return atf(format, 1, emptyRecords(RECORDS_PER_MIP[format & 0x7f] * faces));
    }

    private static function emptyRecords(count:int):ByteArray {
        var records:ByteArray = new ByteArray();
        for (var i:int = 0; i < count; i++) {
            records.writeUnsignedInt(0);
        }
        return records;
    }

    // A 4x4 ATF file of version 3.
    private static function atf(format:int, mipCount:int, records:ByteArray, reservedMipCount:int = 0):ByteArray {
        var result:ByteArray = new ByteArray();
        result.writeUTFBytes("ATF");
        result.writeShort(0);
        result.writeByte(reservedMipCount << 1);
        result.writeByte(0xff);
        result.writeByte(3);
        result.writeUnsignedInt(4 + records.length);
        result.writeByte(format);
        result.writeByte(2);
        result.writeByte(2);
        result.writeByte(mipCount);
        result.writeBytes(records);
        return result;
    }
}
}
