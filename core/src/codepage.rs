use crate::EmulatedPlatform;
use crate::string::{WStr, WString};
use crate::system_locale::SystemLocale;
use encoding_rs::Encoding;
use std::borrow::Cow;
use std::ops::{Bound, Range, RangeBounds};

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

    pub fn encoding(self) -> &'static Encoding {
        match self {
            Self::Windows874 => encoding_rs::WINDOWS_874,
            Self::ShiftJis => encoding_rs::SHIFT_JIS,
            Self::Gbk => encoding_rs::GBK,
            Self::EucKr => encoding_rs::EUC_KR,
            Self::Big5 => encoding_rs::BIG5,
            Self::Windows1250 => encoding_rs::WINDOWS_1250,
            Self::Windows1251 => encoding_rs::WINDOWS_1251,
            Self::Windows1252 => encoding_rs::WINDOWS_1252,
            Self::Windows1253 => encoding_rs::WINDOWS_1253,
            Self::Windows1254 => encoding_rs::WINDOWS_1254,
            Self::Windows1255 => encoding_rs::WINDOWS_1255,
            Self::Windows1256 => encoding_rs::WINDOWS_1256,
            Self::Windows1257 => encoding_rs::WINDOWS_1257,
            Self::Windows1258 => encoding_rs::WINDOWS_1258,
        }
    }

    /// Splits a string from SWF 5 or older into its one-byte and two-byte
    /// characters, assuming that it has one code unit per byte.
    ///
    /// Only the first byte decides how long a character is. If the string ends
    /// after the first byte of a two-byte character, that byte is left out.
    ///
    /// TODO: Strings that come from SWF 6 or newer don't have one code unit per
    /// byte. Flash Player's results for them match using the bytes of the string
    /// in UTF-8.
    pub fn characters(self, platform: EmulatedPlatform, string: &WStr) -> Characters<'_> {
        if !self.is_multi_byte() || !string.iter().any(|unit| self.is_lead_byte(platform, unit)) {
            return Characters {
                string,
                codes: CharacterCodes::Bytes,
            };
        }

        let mut codes = WString::with_capacity(string.len(), true);
        let mut offsets = vec![0];
        let mut units = string.iter();

        while let Some(unit) = units.next() {
            let code = byte_or_unit(unit);

            if self.is_lead_byte(platform, unit) {
                let Some(trail) = units.next() else {
                    break;
                };

                codes.push((code << 8) | (byte_or_unit(trail) & 0xFF));
            } else {
                codes.push(code);
            }

            offsets.push(string.len() - units.len());
        }

        Characters {
            string,
            codes: CharacterCodes::MultiByte { codes, offsets },
        }
    }

    /// Creates a string for SWF 5 or older.
    pub fn decode(self, platform: EmulatedPlatform, bytes: &[u8]) -> WString {
        let string: WString = bytes.iter().copied().map(byte_to_unit).collect();
        let complete = self.without_incomplete_character(platform, &string);

        if complete.len() == string.len() {
            string
        } else {
            complete.into()
        }
    }

    /// Removes the last byte of a string from SWF 5 or older if it's the first
    /// byte of a two-byte character.
    pub fn without_incomplete_character(self, platform: EmulatedPlatform, string: &WStr) -> &WStr {
        let ends_with_lead_byte = string
            .iter()
            .next_back()
            .is_some_and(|unit| self.is_lead_byte(platform, unit));

        if ends_with_lead_byte {
            let characters = self.characters(platform, string);

            characters.slice(..)
        } else {
            string
        }
    }

    /// Whether some of the characters are two bytes long.
    fn is_multi_byte(self) -> bool {
        matches!(self, Self::ShiftJis | Self::Gbk | Self::EucKr | Self::Big5)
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
}

/// The characters of a string.
pub struct Characters<'a> {
    string: &'a WStr,
    codes: CharacterCodes,
}

enum CharacterCodes {
    /// Every character is a code unit.
    CodeUnits,
    /// Every character is a byte, and has one code unit.
    Bytes,
    /// Some characters are two bytes long.
    MultiByte {
        codes: WString,
        /// The code unit each character starts at, and the end of the last one.
        offsets: Vec<usize>,
    },
}

impl<'a> Characters<'a> {
    /// In SWF 6 and newer, the characters are the code units.
    pub fn from_code_units(string: &'a WStr) -> Self {
        Self {
            string,
            codes: CharacterCodes::CodeUnits,
        }
    }

    pub fn len(&self) -> usize {
        match &self.codes {
            CharacterCodes::CodeUnits | CharacterCodes::Bytes => self.string.len(),
            CharacterCodes::MultiByte { codes, .. } => codes.len(),
        }
    }

    /// The code of a character. For two-byte characters, the first byte is the
    /// high one.
    pub fn code(&self, index: usize) -> Option<u16> {
        match &self.codes {
            CharacterCodes::CodeUnits => self.string.get(index),
            CharacterCodes::Bytes => self.string.get(index).map(byte_or_unit),
            CharacterCodes::MultiByte { codes, .. } => codes.get(index),
        }
    }

    /// The codes of all characters.
    pub fn codes(&self) -> impl Iterator<Item = u16> {
        let (string, is_bytes) = match &self.codes {
            CharacterCodes::CodeUnits => (self.string, false),
            CharacterCodes::Bytes => (self.string, true),
            CharacterCodes::MultiByte { codes, .. } => (codes.as_wstr(), false),
        };

        string
            .iter()
            .map(move |unit| if is_bytes { byte_or_unit(unit) } else { unit })
    }

    /// The codes of all characters as a string, for searching.
    pub fn code_string(&self) -> Cow<'_, WStr> {
        match &self.codes {
            // Only code units above 0xFF can have a different code.
            CharacterCodes::Bytes if self.string.is_wide() => {
                Cow::Owned(self.codes().collect::<WString>())
            }
            CharacterCodes::CodeUnits | CharacterCodes::Bytes => self.string.into(),
            CharacterCodes::MultiByte { codes, .. } => codes.as_wstr().into(),
        }
    }

    /// The last byte of each character. In strings that only have one-byte
    /// characters, code units that don't stand for a byte are left as they are.
    pub fn last_bytes(&self) -> impl Iterator<Item = u16> {
        let is_multi_byte = matches!(self.codes, CharacterCodes::MultiByte { .. });

        self.codes()
            .map(move |code| if is_multi_byte { code & 0xFF } else { code })
    }

    /// Converts a range of characters to a range of code units.
    pub fn unit_range(&self, range: impl RangeBounds<usize>) -> Range<usize> {
        let start = match range.start_bound() {
            Bound::Included(start) => *start,
            Bound::Excluded(start) => start + 1,
            Bound::Unbounded => 0,
        };
        let end = match range.end_bound() {
            Bound::Included(end) => end + 1,
            Bound::Excluded(end) => *end,
            Bound::Unbounded => self.len(),
        };

        if let CharacterCodes::MultiByte { offsets, .. } = &self.codes {
            offsets[start]..offsets[end]
        } else {
            start..end
        }
    }

    pub fn slice(&self, range: impl RangeBounds<usize>) -> &'a WStr {
        &self.string[self.unit_range(range)]
    }

    /// Changes the codes of the characters that are one code unit long.
    ///
    /// TODO: The result can be the first byte of a two-byte character. This
    /// happens in `toLowerCase` on Japanese Windows and in `toUpperCase` on Linux
    /// in Traditional Chinese. In Flash Player, it's still a separate character
    /// afterwards. There, `toUpperCase` also turns the byte 0xFF into the code
    /// 0x178, which doesn't fit into a byte.
    pub fn map_single_units(&self, map: impl Fn(u16) -> u16) -> WString {
        let mut result = WString::with_capacity(self.string.len(), self.string.is_wide());

        for (index, code) in self.codes().enumerate() {
            let character = self.slice(index..=index);
            let mapped = map(code);

            if character.len() > 1 || mapped == code {
                result.push_str(character);
            } else {
                result.push(mapped);
            }
        }

        result
    }
}

/// Returns the bytes of a string from SWF 5 or older. Code units that don't
/// stand for a byte are encoded as UTF-8.
pub fn to_bytes(string: &WStr) -> Vec<u8> {
    let mut bytes = Vec::with_capacity(string.len());

    for character in string.chars() {
        let character = character.unwrap_or(char::REPLACEMENT_CHARACTER);
        let byte = u16::try_from(u32::from(character))
            .ok()
            .and_then(unit_to_byte);

        if let Some(byte) = byte {
            bytes.push(byte);
        } else {
            bytes.extend_from_slice(character.encode_utf8(&mut [0; 4]).as_bytes());
        }
    }

    bytes
}

/// The code units Windows-1252 has for the bytes 0x80-0x9F. The other bytes have
/// the same value as their code unit.
const WINDOWS_1252_80_9F: [u16; 32] = [
    0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039,
    0x0152, 0x008D, 0x017D, 0x008F, 0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
];

/// Strings from SWF 5 or older are decoded as Windows-1252, regardless of the
/// codepage. This way, every byte has its own code unit.
pub fn byte_to_unit(byte: u8) -> u16 {
    match byte {
        0x80..=0x9F => WINDOWS_1252_80_9F[usize::from(byte - 0x80)],
        _ => byte.into(),
    }
}

/// The reverse of [`byte_to_unit`].
pub fn unit_to_byte(unit: u16) -> Option<u8> {
    if let Ok(byte) = u8::try_from(unit) {
        return Some(byte);
    }

    (0x80..=0x9F).find(|&byte| byte_to_unit(byte) == unit)
}

/// Returns the byte a code unit stands for, or the code unit if there is none.
fn byte_or_unit(unit: u16) -> u16 {
    unit_to_byte(unit).map_or(unit, u16::from)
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
    fn units_match_windows_1252() {
        for byte in 0..=u8::MAX {
            let bytes = [byte];
            let (decoded, _) = WINDOWS_1252.decode_without_bom_handling(&bytes);
            let units: Vec<_> = decoded.encode_utf16().collect();

            assert_eq!(units.len(), 1);
            assert_eq!(byte_to_unit(byte), units[0]);
            assert_eq!(unit_to_byte(units[0]), Some(byte));
        }
    }
}
