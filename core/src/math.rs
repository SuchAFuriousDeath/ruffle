mod matrix3d;

pub(crate) use matrix3d::Orientation3D;

/// The Flash Player whose floating-point results to match where they differ
/// between platforms.
#[derive(Copy, Clone, Debug)]
#[cfg_attr(feature = "serde", derive(serde::Deserialize))]
#[cfg_attr(feature = "serde", serde(rename_all = "lowercase"))]
pub enum MathPlatform {
    /// Flash Player for Linux and macOS.
    Unix,
}

impl MathPlatform {
    /// The platform whose results Ruffle matches by default. So far, only
    /// Flash Player for Unix is matched.
    pub fn target() -> Self {
        Self::Unix
    }
}
