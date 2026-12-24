use crate::EmulatedPlatform;
use crate::string::WStr;
use crate::system_locale::SystemLocale;
use std::iter;

/// The encoding Flash Player uses for some of the text that isn't Unicode. It
/// depends on the locale of the system.
///
/// The values are the numbers Windows uses.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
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
    /// Western European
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

impl Codepage {
    /// Returns the default ANSI codepage Windows has for a locale. Some locales
    /// have none, use Windows-1252 for most of them.
    pub fn for_locale(locale: &SystemLocale) -> Self {
        let locale = locale.language_identifier();
        let script = locale.script.as_ref().map(|script| script.as_str());
        let region = locale.region.as_ref().map(|region| region.as_str());
        let is_cyrillic = script == Some("Cyrl");

        match locale.language.as_str() {
            "th" => Self::Windows874,
            "ja" => Self::ShiftJis,
            "zh" => match (script, region) {
                (Some("Hant"), _) | (None, Some("HK" | "MO" | "TW")) => Self::Big5,
                _ => Self::Gbk,
            },
            "ko" => Self::EucKr,
            "az" | "bs" | "sr" | "uz" if is_cyrillic => Self::Windows1251,
            "bs" | "cs" | "hr" | "hu" | "pl" | "ro" | "sk" | "sl" | "sq" | "sr" | "tk" => {
                Self::Windows1250
            }
            "ba" | "be" | "bg" | "ky" | "mk" | "mn" | "ru" | "sah" | "tg" | "tt" | "uk" => {
                Self::Windows1251
            }
            "el" => Self::Windows1253,
            "az" | "tr" | "uz" => Self::Windows1254,
            "he" => Self::Windows1255,
            "ar" | "fa" | "ku" | "pa" | "prs" | "sd" | "ug" | "ur" => Self::Windows1256,
            "tzm" if script == Some("Arab") => Self::Windows1256,
            "et" | "lt" | "lv" => Self::Windows1257,
            "vi" => Self::Windows1258,
            _ => Self::Windows1252,
        }
    }

    /// The number of characters in a string from SWF 5 or older.
    pub fn character_count(self, platform: EmulatedPlatform, string: &WStr) -> usize {
        if !self.is_multi_byte() {
            return string.len();
        }

        self.characters(platform, string).count()
    }

    /// The number of bytes in a string from SWF 5 or older, not counting an
    /// incomplete character at the end.
    pub fn byte_count(self, platform: EmulatedPlatform, string: &WStr) -> usize {
        if !self.is_multi_byte() {
            return string.len();
        }

        self.characters(platform, string).map(WStr::len).sum()
    }

    /// Splits a string into its one-byte and two-byte characters, assuming that
    /// it has one code unit per byte.
    ///
    /// Only the first byte decides how long a character is. If the string ends
    /// after the first byte of a two-byte character, that byte is left out.
    ///
    /// TODO: Flash Player already removes that byte when it creates the string.
    ///
    /// TODO: Some strings don't have one code unit per byte: the ones created by
    /// `mbchr`, and the ones that come from SWF 6 or newer. Flash Player's
    /// results for the latter match counting the bytes of the string in UTF-8.
    fn characters(self, platform: EmulatedPlatform, string: &WStr) -> impl Iterator<Item = &WStr> {
        let mut rest = string;

        iter::from_fn(move || {
            let len = if self.is_lead_byte(platform, rest.get(0)?) {
                2
            } else {
                1
            };

            let (character, tail) = rest.split_at_checked(len)?;
            rest = tail;

            Some(character)
        })
    }

    /// Whether this is the first byte of a two-byte character.
    ///
    /// TODO: Find out which bytes these are in Flash Player for macOS.
    fn is_lead_byte(self, platform: EmulatedPlatform, unit: u16) -> bool {
        let Some(byte) = unit_to_byte(unit) else {
            return false;
        };

        match (self, platform) {
            (Self::ShiftJis, EmulatedPlatform::Linux) => {
                matches!(byte, 0x81..=0x9F | 0xA1..=0xFE)
            }
            (Self::ShiftJis, _) => matches!(byte, 0x81..=0x9F | 0xE0..=0xFC),
            (Self::Gbk | Self::EucKr, EmulatedPlatform::Linux) => matches!(byte, 0xA1..=0xFE),
            (Self::Big5, EmulatedPlatform::Linux) => matches!(byte, 0xA1..=0xF9),
            (Self::Gbk | Self::EucKr | Self::Big5, _) => matches!(byte, 0x81..=0xFE),
            _ => false,
        }
    }

    /// Whether some of the characters are two bytes long.
    fn is_multi_byte(self) -> bool {
        matches!(self, Self::ShiftJis | Self::Gbk | Self::EucKr | Self::Big5)
    }
}

/// Strings from the SWF are decoded as Windows-1252, while `chr` creates code
/// units with the value of the byte.
fn unit_to_byte(unit: u16) -> Option<u8> {
    let byte = match unit {
        0x20AC => 0x80,
        0x201A => 0x82,
        0x0192 => 0x83,
        0x201E => 0x84,
        0x2026 => 0x85,
        0x2020 => 0x86,
        0x2021 => 0x87,
        0x02C6 => 0x88,
        0x2030 => 0x89,
        0x0160 => 0x8A,
        0x2039 => 0x8B,
        0x0152 => 0x8C,
        0x017D => 0x8E,
        0x2018 => 0x91,
        0x2019 => 0x92,
        0x201C => 0x93,
        0x201D => 0x94,
        0x2022 => 0x95,
        0x2013 => 0x96,
        0x2014 => 0x97,
        0x02DC => 0x98,
        0x2122 => 0x99,
        0x0161 => 0x9A,
        0x203A => 0x9B,
        0x0153 => 0x9C,
        0x017E => 0x9E,
        0x0178 => 0x9F,
        _ => return u8::try_from(unit).ok(),
    };

    Some(byte)
}

#[cfg(test)]
mod tests {
    use super::*;
    use encoding_rs::WINDOWS_1252;

    #[test]
    fn codepage_depends_on_script_and_region() {
        for (locale, codepage) in [
            ("en-US", Codepage::Windows1252),
            ("ja-JP", Codepage::ShiftJis),
            ("zh", Codepage::Gbk),
            ("zh-CN", Codepage::Gbk),
            ("zh-Hans-HK", Codepage::Gbk),
            ("zh-HK", Codepage::Big5),
            ("zh-Hant-MY", Codepage::Big5),
            ("sr-Latn-RS", Codepage::Windows1250),
            ("sr-Cyrl-RS", Codepage::Windows1251),
            ("uz-Latn-UZ", Codepage::Windows1254),
            ("uz-Cyrl-UZ", Codepage::Windows1251),
            ("hi-IN", Codepage::Windows1252),
            ("tzm-Latn-DZ", Codepage::Windows1252),
            ("tzm-Arab-MA", Codepage::Windows1256),
        ] {
            let locale = locale.parse().unwrap();

            assert_eq!(Codepage::for_locale(&locale), codepage, "{locale:?}");
        }
    }

    #[test]
    fn unit_to_byte_reverses_windows_1252() {
        for byte in 0..=u8::MAX {
            let bytes = [byte];
            let (decoded, _) = WINDOWS_1252.decode_without_bom_handling(&bytes);
            let units: Vec<_> = decoded.encode_utf16().collect();

            assert_eq!(units.len(), 1);
            assert_eq!(unit_to_byte(units[0]), Some(byte));
        }
    }
}
