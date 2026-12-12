mod matrix3d;
mod x87;

pub(crate) use matrix3d::Orientation3D;

/// The Flash Player whose floating-point results to match where they differ
/// between platforms.
#[derive(Copy, Clone, Debug)]
#[cfg_attr(feature = "serde", derive(serde::Deserialize))]
#[cfg_attr(feature = "serde", serde(rename_all = "lowercase"))]
pub enum MathPlatform {
    /// Flash Player for Linux and macOS.
    Unix,

    /// Flash Player for Windows, as measured on x64. Its results match doing
    /// some of the f32 calculations of Flash Player for Unix at f64
    /// precision, and calculating the sines and cosines of `recompose` and
    /// the rotations like the x87 `FSIN` and `FCOS` instructions.
    Windows,
}
