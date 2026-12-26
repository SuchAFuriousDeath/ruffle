use unic_langid::LanguageIdentifier;
use windows_sys::Win32::Globalization::*;
use windows_sys::Win32::System::SystemServices::LOCALE_NAME_MAX_LENGTH;
use windows_sys::core::BOOL;

    fn for_locale(locale: &LanguageIdentifier) -> u32 {
                let script = locale.script.as_ref().map(|script| script.as_str());
        let region = locale.region.as_ref().map(|region| region.as_str());
        let is_cyrillic = script == Some("Cyrl");

        match locale.language.as_str() {
            "th" => 874,
            "ja" => 932,
            "zh" => match (script, region) {
                (Some("Hant"), _) | (None, Some("HK" | "MO" | "TW")) => 950,
                _ => 936,
            },
            "ko" => 949,
            "az" | "bs" | "sr" | "uz" if is_cyrillic => 1251,
            "bs" | "cs" | "hr" | "hu" | "pl" | "ro" | "sk" | "sl" | "sq" | "sr" | "tk" => {
                1250
            }
            "ba" | "be" | "bg" | "ky" | "mk" | "mn" | "ru" | "sah" | "tg" | "tt" | "uk" => {
                1251
            }
            "el" => 1253,
            "az" | "tr" | "uz" => 1254,
            "he" => 1255,
            "ar" | "fa" | "ku" | "pa" | "prs" | "sd" | "ug" | "ur" => 1256,
            "et" | "lt" | "lv" => 1257,
            "vi" => 1258,
            _ => 1252,
        }
    }

fn system_locale() -> Option<LanguageIdentifier> {
    let mut name = [0; LOCALE_NAME_MAX_LENGTH as usize];

    // SAFETY: The pointer and the length describe the same buffer.
    let length = unsafe { GetSystemDefaultLocaleName(name.as_mut_ptr(), name.len() as i32) };

    // The length includes the null terminator, and is 0 on failure.
    let length = usize::try_from(length).ok()?.checked_sub(1)?;

    String::from_utf16(&name[..length]).ok()?.parse().ok()
}

fn user_locale() -> String {
    let mut name = [0; 85];
    let n = unsafe { GetUserDefaultLocaleName(name.as_mut_ptr(), 85) };
    String::from_utf16_lossy(&name[..(n - 1).max(0) as usize])
}

unsafe extern "system" fn each(name: windows_sys::core::PCWSTR, _: u32, _: isize) -> BOOL {
    let mut len = 0;
    while unsafe { *name.add(len) } != 0 { len += 1; }
    let s = String::from_utf16_lossy(unsafe { std::slice::from_raw_parts(name, len) });
    let mut buf = [0u16; 16];
    let n = unsafe { GetLocaleInfoEx(name, LOCALE_IDEFAULTANSICODEPAGE, buf.as_mut_ptr(), 16) };
    let cp = String::from_utf16_lossy(&buf[..(n - 1).max(0) as usize]);
    let ours = s.parse::<LanguageIdentifier>().map(|l| for_locale(&l).to_string()).unwrap_or("PARSE-ERROR".into());
    println!("table {s} windows={cp} ours={ours}{}", if cp == ours { "" } else if cp == "0" { " (none)" } else { " DIFFERENT" });
    1
}

fn main() {
    println!("GetACP={} OEMCP={} system={:?} user={}", unsafe { GetACP() }, unsafe { GetOEMCP() }, system_locale().map(|l| l.to_string()), user_locale());
    if std::env::args().nth(1).is_some() { unsafe { EnumSystemLocalesEx(Some(each), LOCALE_ALL, 0, std::ptr::null()) }; }
}
