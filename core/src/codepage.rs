/// The system codepage of the emulated Flash Player, which it uses for some of
/// the text that isn't Unicode. The values are the numbers Windows uses.
///
/// This is independent of the codepage of the system Ruffle runs on.
#[derive(Default, Clone, Copy, Debug, Eq, PartialEq)]
#[cfg_attr(feature = "serde", derive(serde::Deserialize))]
#[cfg_attr(feature = "serde", serde(rename_all = "kebab-case"))]
#[repr(u16)]
pub enum Codepage {
    /// Thai
    Windows874 = 874,
    /// Japanese
    ShiftJis = 932,
    /// Simplified Chinese
    Gbk = 936,
    /// Korean
    EucKr = 949,
    /// Traditional Chinese
    Big5 = 950,
    /// Central European
    Windows1250 = 1250,
    /// Cyrillic
    Windows1251 = 1251,
    /// Western European. This is the default, as Ruffle uses it for such text.
    #[default]
    Windows1252 = 1252,
    /// Greek
    Windows1253 = 1253,
    /// Turkish
    Windows1254 = 1254,
    /// Hebrew
    Windows1255 = 1255,
    /// Arabic
    Windows1256 = 1256,
    /// Baltic
    Windows1257 = 1257,
    /// Vietnamese
    Windows1258 = 1258,
}
