// Draws into a BitmapData that is much wider than the largest GPU texture
// and only a few pixels high, then reads pixels back.

import flash.display.BitmapData;
import flash.geom.Matrix;

var bd = new BitmapData(1000000, 16, true, 0);
trace("width: " + bd.width + ", height: " + bd.height);

var clip = _root.createEmptyMovieClip("clip", _root.getNextHighestDepth());
clip.beginFill(0xFF0000);
clip.moveTo(0, 0);
clip.lineTo(100, 0);
clip.lineTo(100, 16);
clip.lineTo(0, 16);
clip.lineTo(0, 0);
clip.endFill();

bd.draw(clip);
bd.draw(clip, new Matrix(1, 0, 0, 1, 999900, 0));
trace("drawn");

var points = [
    [0, 0], [50, 8], [99, 15], [100, 0], [500000, 8],
    [999899, 0], [999900, 0], [999999, 15]
];

for (var i = 0; i < points.length; i++) {
    var x = points[i][0];
    var y = points[i][1];
    trace("getPixel32(" + x + ", " + y + "): " + bd.getPixel32(x, y).toString(16));
}

trace("done");
