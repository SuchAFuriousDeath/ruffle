//! Prints the math grid (same layout as the Flash probes) using Rust std
//! (`std` = platform libm) and the pure-Rust `libm` crate.
use std::hint::black_box;

fn hx(x: f64) -> String {
    format!("{:016x}", x.to_bits())
}

fn num(s: &str) -> f64 {
    f64::from_bits(u64::from_str_radix(s, 16).unwrap())
}

struct Std;
struct Libm;

trait M {
    fn sqrt(x: f64) -> f64;
    fn sin(x: f64) -> f64;
    fn cos(x: f64) -> f64;
    fn tan(x: f64) -> f64;
    fn asin(x: f64) -> f64;
    fn acos(x: f64) -> f64;
    fn atan(x: f64) -> f64;
    fn exp(x: f64) -> f64;
    fn ln(x: f64) -> f64;
    fn atan2(y: f64, x: f64) -> f64;
    fn pow(x: f64, y: f64) -> f64;
    fn fmod(x: f64, y: f64) -> f64;
}

impl M for Std {
    fn sqrt(x: f64) -> f64 { x.sqrt() }
    fn sin(x: f64) -> f64 { x.sin() }
    fn cos(x: f64) -> f64 { x.cos() }
    fn tan(x: f64) -> f64 { x.tan() }
    fn asin(x: f64) -> f64 { x.asin() }
    fn acos(x: f64) -> f64 { x.acos() }
    fn atan(x: f64) -> f64 { x.atan() }
    fn exp(x: f64) -> f64 { x.exp() }
    fn ln(x: f64) -> f64 { x.ln() }
    fn atan2(y: f64, x: f64) -> f64 { y.atan2(x) }
    fn pow(x: f64, y: f64) -> f64 { x.powf(y) }
    fn fmod(x: f64, y: f64) -> f64 { x % y }
}

impl M for Libm {
    fn sqrt(x: f64) -> f64 { libm::sqrt(x) }
    fn sin(x: f64) -> f64 { libm::sin(x) }
    fn cos(x: f64) -> f64 { libm::cos(x) }
    fn tan(x: f64) -> f64 { libm::tan(x) }
    fn asin(x: f64) -> f64 { libm::asin(x) }
    fn acos(x: f64) -> f64 { libm::acos(x) }
    fn atan(x: f64) -> f64 { libm::atan(x) }
    fn exp(x: f64) -> f64 { libm::exp(x) }
    fn ln(x: f64) -> f64 { libm::log(x) }
    fn atan2(y: f64, x: f64) -> f64 { libm::atan2(y, x) }
    fn pow(x: f64, y: f64) -> f64 { libm::pow(x, y) }
    fn fmod(x: f64, y: f64) -> f64 { libm::fmod(x, y) }
}

fn as_min(x: f64, y: f64) -> f64 {
    if x.is_nan() || y.is_nan() { f64::NAN } else if x < y || (x == y && x.is_sign_negative()) { x } else { y }
}

fn as_max(x: f64, y: f64) -> f64 {
    if x.is_nan() || y.is_nan() { f64::NAN } else if x > y || (x == y && x.is_sign_positive()) { x } else { y }
}

fn run<T: M>(tag: &str, inputs: &str) {
    let (mut u, mut b) = (0, 0);
    for line in inputs.lines() {
        let mut it = line.split(' ');
        match it.next() {
            Some("U") => {
                let x = black_box(num(it.next().unwrap()));
                let r = [T::sqrt(x), x.abs(), x.floor(), x.ceil(), (x + 0.5).floor(), T::sin(x), T::cos(x), T::tan(x),
                    T::asin(x), T::acos(x), T::atan(x), T::exp(x), T::ln(x)];
                println!("{tag} U {u} {} | {}", hx(x), r.map(hx).join(" "));
                u += 1;
            }
            Some("B") => {
                let x = black_box(num(it.next().unwrap()));
                let y = black_box(num(it.next().unwrap()));
                let r = [x + y, x - y, x * y, x / y, T::fmod(x, y), T::atan2(x, y), T::pow(x, y), as_min(x, y), as_max(x, y)];
                println!("{tag} B {b} {} {} | {}", hx(x), hx(y), r.map(hx).join(" "));
                b += 1;
            }
            _ => {}
        }
    }
}

fn main() {
    let path = std::env::args().nth(1).expect("inputs.txt");
    let inputs = std::fs::read_to_string(path).unwrap();
    run::<Std>("std", &inputs);
    run::<Libm>("libm", &inputs);
}
