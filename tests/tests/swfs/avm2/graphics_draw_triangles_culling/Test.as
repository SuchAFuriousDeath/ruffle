package {
    import flash.display.GraphicsEndFill;
    import flash.display.GraphicsSolidFill;
    import flash.display.GraphicsTrianglePath;
    import flash.display.IGraphicsData;
    import flash.display.Shape;
    import flash.display.Sprite;

    // Tests the culling argument of Graphics.drawTriangles.
    //
    // drawTriangles is called with each accepted culling, the same strings
    // with their case changed, other strings and null. It's also called with
    // an invalid and a valid culling on invalid or empty geometry. The result,
    // or the stack trace of the caught error, is traced.
    //
    // Each valid culling is used to draw a triangle and a reversed one with
    // drawTriangles (also with a null culling) and with drawGraphicsData,
    // tracing whether a point inside the triangle hits the shape.
    public class Test extends Sprite {
        private static const CULLINGS:Array = [
            "none", "positive", "negative", "Positive", "NEGATIVE", "None", "",
            "foo", null
        ];

        public function Test() {
            testCulling();
            testCullingWithBadGeometry();
            testDrawTrianglesHits();
            testDrawGraphicsDataHits();

            trace("// Done");
        }

        private static function testCulling():void {
            trace("// Graphics.drawTriangles culling");
            for each (var culling:* in CULLINGS) {
                traceDrawTriangles(describe(culling), triangle(), null, culling);
            }
        }

        private static function testCullingWithBadGeometry():void {
            trace("// Graphics.drawTriangles culling with invalid or empty geometry");
            var geometries:Array = [
                {
                    label: "3 numbers",
                    vertices: Vector.<Number>([0, 0, 10]),
                    indices: null
                },
                {
                    label: "4 numbers",
                    vertices: Vector.<Number>([0, 0, 10, 0]),
                    indices: null
                },
                {
                    label: "2 indices",
                    vertices: triangle(),
                    indices: Vector.<int>([0, 1])
                },
                {
                    label: "no vertices",
                    vertices: Vector.<Number>([]),
                    indices: null
                },
                {
                    label: "empty indices",
                    vertices: triangle(),
                    indices: Vector.<int>([])
                },
                {
                    label: "first index out of bounds",
                    vertices: triangle(),
                    indices: Vector.<int>([5, 0, 1, 0, 1, 2])
                },
                {
                    label: "all indices out of bounds",
                    vertices: triangle(),
                    indices: Vector.<int>([3, 4, 5])
                }
            ];
            for each (var geometry:Object in geometries) {
                var vertices:Vector.<Number> = geometry.vertices;
                var indices:Vector.<int> = geometry.indices;
                for each (var culling:String in ["foo", "none"]) {
                    var label:String = geometry.label + ", " + describe(culling);
                    traceDrawTriangles(label, vertices, indices, culling);
                }
            }
        }

        private function testDrawTrianglesHits():void {
            trace("// Graphics.drawTriangles culling hit tests");
            for each (var culling:* in ["none", "positive", "negative", null]) {
                traceHits(culling, drawTrianglesShape);
            }
        }

        private function testDrawGraphicsDataHits():void {
            trace("// Graphics.drawGraphicsData culling hit tests");
            for each (var culling:String in ["none", "positive", "negative"]) {
                traceHits(culling, drawGraphicsDataShape);
            }
        }

        private static function triangle():Vector.<Number> {
            return Vector.<Number>([0, 0, 10, 0, 0, 10]);
        }

        private static function reversedTriangle():Vector.<Number> {
            return Vector.<Number>([0, 0, 0, 10, 10, 0]);
        }

        private static function drawTrianglesShape(
            vertices:Vector.<Number>,
            culling:*
        ):Shape {
            var shape:Shape = new Shape();
            shape.graphics.beginFill(0);
            shape.graphics.drawTriangles(vertices, null, null, culling);
            shape.graphics.endFill();

            return shape;
        }

        private static function drawGraphicsDataShape(
            vertices:Vector.<Number>,
            culling:String
        ):Shape {
            var data:Vector.<IGraphicsData> = new Vector.<IGraphicsData>();
            data.push(new GraphicsSolidFill(0));
            data.push(new GraphicsTrianglePath(vertices, null, null, culling));
            data.push(new GraphicsEndFill());

            var shape:Shape = new Shape();
            shape.graphics.drawGraphicsData(data);

            return shape;
        }

        private static function traceDrawTriangles(
            label:String,
            vertices:Vector.<Number>,
            indices:Vector.<int>,
            culling:*
        ):void {
            traceResult(label, function():* {
                new Shape().graphics.drawTriangles(vertices, indices, null, culling);

                return "drawn";
            });
        }

        private function traceHits(culling:*, draw:Function):void {
            traceResult(describe(culling) + ", triangle", function():* {
                return hits(draw(triangle(), culling));
            });
            traceResult(describe(culling) + ", reversed", function():* {
                return hits(draw(reversedTriangle(), culling));
            });
        }

        private function hits(shape:Shape):Boolean {
            addChild(shape);
            var hit:Boolean = shape.hitTestPoint(2, 2, true);
            removeChild(shape);

            return hit;
        }

        private static function traceResult(label:String, f:Function):void {
            try {
                trace(label + " -> " + f());
            } catch (e:Error) {
                trace(label + " -> " + e.getStackTrace());
            }
        }

        private static function describe(value:*):String {
            return value is String ? "\"" + value + "\"" : String(value);
        }
    }
}
