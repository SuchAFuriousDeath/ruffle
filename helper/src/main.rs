use windows_sys::Win32::Globalization::*;
fn s(b: &[u16], n: i32) -> String { String::from_utf16_lossy(&b[..(n - 1).max(0) as usize]) }
fn multi(f: unsafe extern "system" fn(u32, *mut u32, *mut u16, *mut u32) -> i32, flags: u32) -> String {
    let (mut n, mut b, mut c) = (0u32, [0u16; 512], 512u32);
    let ok = unsafe { f(MUI_LANGUAGE_NAME | flags, &mut n, b.as_mut_ptr(), &mut c) };
    if ok == 0 { return "fail".into(); }
    String::from_utf16_lossy(&b[..c as usize]).trim_end_matches('\0').replace('\0', ",")
}
fn main() {
    unsafe {
        let (mut a, mut b) = ([0u16; 85], [0u16; 85]);
        let n = GetSystemDefaultLocaleName(a.as_mut_ptr(), 85);
        let m = GetUserDefaultLocaleName(b.as_mut_ptr(), 85);
        println!("UserUI={:04x} SystemUI={:04x} UserLang={:04x} SysLang={:04x} ThreadLocale={:04x} ThreadUI={:04x} sysname={} username={} ACP={} userPref=[{}] sysPref=[{}] threadPref=[{}]",
            GetUserDefaultUILanguage(), GetSystemDefaultUILanguage(), GetUserDefaultLangID(), GetSystemDefaultLangID(), GetThreadLocale(), GetThreadUILanguage(),
            s(&a, n), s(&b, m), GetACP(),
            multi(GetUserPreferredUILanguages, 0), multi(GetSystemPreferredUILanguages, 0), multi(GetThreadPreferredUILanguages, MUI_UI_FALLBACK));
    }
}
