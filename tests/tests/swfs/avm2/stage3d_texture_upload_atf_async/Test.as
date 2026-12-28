package {
import flash.display.Sprite;
import flash.display.Stage3D;
import flash.display3D.Context3D;
import flash.display3D.Context3DTextureFormat;
import flash.display3D.textures.Texture;
import flash.events.Event;
import flash.utils.ByteArray;

public class Test extends Sprite {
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

        testNull();
        testValidData();
    }

    private function testNull():void {
        trace("// null");
        try {
            createTexture().uploadCompressedTextureFromByteArray(null, 0, true);
            trace("no error");
        } catch (e:Error) {
            trace(Object(e).constructor);
            trace(e.getStackTrace());
        }
    }

    // The data is changed right after the call.
    private function testValidData():void {
        trace("// Valid data");
        var data:ByteArray = validAtf();
        data.position = 2;

        var texture:Texture = createTexture();
        texture.addEventListener("textureReady", onTextureReady);
        texture.uploadCompressedTextureFromByteArray(data, 0, true);
        trace("after the call, position " + data.position);
        data.clear();
    }

    private function onTextureReady(event:Event):void {
        trace(event);
        trace("// Done");
    }

    private function createTexture():Texture {
        return context.createTexture(4, 4, Context3DTextureFormat.BGRA, false);
    }

    private static function validAtf():ByteArray {
        var recordLength:int = MIP_4X4.length / 2;
        var result:ByteArray = new ByteArray();
        result.writeUTFBytes("ATF");
        result.writeUnsignedInt(0xff);
        result.writeByte(3);
        result.writeUnsignedInt(8 + recordLength);
        // Format (RGBA8888), log2 width, log2 height, mip count
        result.writeUnsignedInt(0x01020201);
        result.writeUnsignedInt(recordLength);
        for (var i:int = 0; i < MIP_4X4.length; i += 2) {
            result.writeByte(parseInt(MIP_4X4.substr(i, 2), 16));
        }
        return result;
    }
}
}
