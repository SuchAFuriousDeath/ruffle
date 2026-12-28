package {
import flash.display.Sprite;
import flash.display.Stage3D;
import flash.display3D.Context3D;
import flash.display3D.Context3DTextureFormat;
import flash.display3D.textures.Texture;
import flash.events.Event;
import flash.utils.ByteArray;

public class Test extends Sprite {
    private static const RGBA8888:int = 1;
    private static const RAW_COMPRESSED_ALPHA:int = 5;

    // The 4x4 mip of tests/swfs/avm2/stage3d_texture_bytearray/circle.atf.
    private static const MIP_4X4:String =
        "4949bc0108000000050001bc0100100000004a00000080bc0400010000000400000081bc04000100000004000000" +
        "c0bc0400010000005a000000c1bc040001000000880000000000000024c3dd6f034efe4bb1853d77768dc90f574d" +
        "50484f544f001900c17100030003300083c83c83c0108f23c8f000046fff00010000010096e132f29b16c7b5272c" +
        "1ca3f14631b86e0184b060e0c8c1984e04210404210604210404210810841810841ab14bdcbf90d0b44085089085" +
        "1079262496270475a4a0938d0a3193b1c20a46105308a042212021109810884808442810884c0844268c34";

    private var context:Context3D;

    public function Test() {
        var stage3D:Stage3D = stage.stage3Ds[0];
        stage3D.addEventListener(Event.CONTEXT3D_CREATE, onContextCreated);
        stage3D.requestContext3D();
    }

    private function onContextCreated(event:Event):void {
        context = Stage3D(event.target).context3D;
        context.configureBackBuffer(64, 64, 0, false);

        testSignature();
        testOldHeader();
        testNewHeader();
        testValidData();
        testLengths();
        testFields();
        testOffsets();
        testDxt5Lengths();
        trace("// Done");
    }

    private function testSignature():void {
        trace("// Signature");
        upload("null", null);
        upload("empty", new ByteArray());
        upload("A", hex("41"));
        upload("ATF", hex("415446"));
        upload("ATF + 2 bytes", hex("4154460000"));
        upload("6 bytes without signature", hex("010101010101"));
        upload("12 bytes without signature", hex("010101010101010101010101"));
    }

    // The old header is the signature and a 24-bit length.
    private function testOldHeader():void {
        trace("// Old header");
        upload("header only", hex("415446" + "000000"));
        upload("1 byte after the header", hex("415446" + "000000" + "01"));
        upload("3 bytes after the header", hex("415446" + "000000" + "010202"));
        upload("length 0, no records", hex("415446" + "000000" + "01020201"));
        upload("length 4, no records", hex("415446" + "000004" + "01020201"));
        upload("length 5, 4 bytes", hex("415446" + "000005" + "01020201"));
        upload("length 100, no records", hex("415446" + "000064" + "01020201"));
    }

    // The new header is the signature, three reserved bytes, 0xff, the version
    // and a 32-bit length.
    private function testNewHeader():void {
        trace("// New header");
        upload("7 bytes", hex("415446000000ff"));
        upload("8 bytes", hex("415446000000ff03"));
        upload("11 bytes", hex("415446000000ff03" + "000000"));
        upload("header only", hex("415446000000ff03" + "00000000"));
        upload("1 byte after the header", hex("415446000000ff03" + "00000000" + "01"));
        upload("3 bytes after the header", hex("415446000000ff03" + "00000000" + "010202"));
        upload("length 0, no records", hex("415446000000ff03" + "00000000" + "01020201"));
        upload("length 4, no records", hex("415446000000ff03" + "00000004" + "01020201"));
        upload("length 5, 4 bytes", hex("415446000000ff03" + "00000005" + "01020201"));
        upload("length 100, no records", hex("415446000000ff03" + "00000064" + "01020201"));
        upload("little-endian length 4", hex("415446000000ff03" + "04000000" + "01020201"));
        upload("record length cut", hex("415446000000ff03" + "00000006" + "01020201" + "0000"));
    }

    private function testValidData():void {
        trace("// Valid data");
        upload("valid", atf({}));
        upload("trailing byte", atf({trailingBytes: 1}));
        upload("mip count 2, one record", atf({mipCount: 2}));
    }

    private function testLengths():void {
        trace("// Lengths that don't match the data");
        upload("length 1 too long", atf({lengthDelta: 1}));
        upload("length 1 too short", atf({lengthDelta: -1}));
        upload("record length 1 too long", atf({recordLengthDelta: 1}));
        upload("record length 1 too short", atf({recordLengthDelta: -1}));
        upload("record cut in half", atf({records: [hex(MIP_4X4.substr(0, 200))], recordLengthDelta: 113}));
    }

    private function testFields():void {
        trace("// Format, size and mip count");
        upload("format 0x7f", atf({format: 0x7f}));

        for each (var logWidth:int in [12, 13, 31, 32, 255]) {
            upload("log2 width " + logWidth, atf({logWidth: logWidth}));
        }

        upload("log2 height 13", atf({logHeight: 13}));
        upload("mip count 0", atf({mipCount: 0}));
    }

    private function testOffsets():void {
        trace("// Offsets");
        var data:ByteArray = hex("010203");
        data.position = data.length;
        data.writeBytes(atf({}));
        upload("3 bytes before the data, offset 3", data, 3);
        upload("offset at the end", hex("01020304"), 4);
        upload("offset past the end", hex("01020304"), 10);
    }

    // A 4x4 mip has 16 bytes of DXT5 data.
    private function testDxt5Lengths():void {
        trace("// DXT5 data lengths");
        for each (var length:int in [0, 1, 15, 16, 17, 32]) {
            var dxt5:ByteArray = new ByteArray();
            dxt5.length = length;
            var empty:ByteArray = new ByteArray();
            upload(length + " bytes", atf({format: RAW_COMPRESSED_ALPHA, records: [dxt5, empty, empty, empty]}),
                0, Context3DTextureFormat.COMPRESSED_ALPHA);
        }
    }

    private function upload(name:String, data:ByteArray, offset:uint = 0,
                            textureFormat:String = "bgra"):void {
        var texture:Texture = context.createTexture(4, 4, textureFormat, false);
        try {
            texture.uploadCompressedTextureFromByteArray(data, offset);
            trace(name + ": no error");
        } catch (e:Error) {
            trace(name + ": " + Object(e).constructor);
            trace(e.getStackTrace());
        }
        texture.dispose();
    }

    // A new-header ATF file, by default a valid 4x4 one with one mip.
    private static function atf(options:Object):ByteArray {
        var fields:Object = {
            format: RGBA8888,
            logWidth: 2,
            logHeight: 2,
            mipCount: 1,
            records: [hex(MIP_4X4)],
            lengthDelta: 0,
            recordLengthDelta: 0,
            trailingBytes: 0
        };
        for (var key:String in options) {
            fields[key] = options[key];
        }

        var body:ByteArray = new ByteArray();
        body.writeByte(fields.format);
        body.writeByte(fields.logWidth);
        body.writeByte(fields.logHeight);
        body.writeByte(fields.mipCount);
        for each (var record:ByteArray in fields.records) {
            body.writeUnsignedInt(record.length + fields.recordLengthDelta);
            body.writeBytes(record);
        }

        var result:ByteArray = hex("415446000000ff03");
        result.position = result.length;
        result.writeUnsignedInt(body.length + fields.lengthDelta);
        result.writeBytes(body);
        result.length += fields.trailingBytes;
        return result;
    }

    private static function hex(value:String):ByteArray {
        var result:ByteArray = new ByteArray();
        for (var i:int = 0; i < value.length; i += 2) {
            result.writeByte(parseInt(value.substr(i, 2), 16));
        }
        return result;
    }
}
}
