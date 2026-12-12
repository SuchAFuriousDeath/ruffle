//! Sines and cosines like the x87 `FSIN` and `FCOS` instructions.
//!
//! As documented by Intel, these reduce the argument modulo pi/2 with an
//! approximation of pi that has 66 significant bits, so their results drift
//! away from the true sine and cosine for large arguments and close to
//! multiples of pi/2. Their results are calculated here with integer
//! arithmetic, so that they don't depend on the host: the sine or cosine of
//! the reduced argument, to about 90 bits with a Taylor series, rounded to
//! the 64 bits of an x87 register and then to f64. That only differs from
//! rounding the exact value when it lies within about 2^-90 of a rounding
//! boundary.

/// Pi rounded to 66 significant bits, in units of 2^-64. This is also pi/2 in
/// units of 2^-65.
const HALF_PI: u128 = 0x3_243f_6a88_85a3_08d3;

/// The number of fractional bits of the fixed-point values below.
const FRACTION_BITS: u32 = 126;

/// 1 as a fixed-point value.
const ONE: u128 = 1 << FRACTION_BITS;

/// `FSIN` and `FCOS` only accept arguments below 2^63 in magnitude.
const RANGE: f64 = (1u64 << 63) as f64;

/// Below 2^-33, the sine rounds to the argument and the cosine to 1.
const TINY: f64 = 1.0 / (1u64 << 33) as f64;

/// The unit of reduced remainders, 2^-65, as a divisor.
const REMAINDER_SCALE: f64 = (1u128 << 65) as f64;

/// The sine and cosine of `x`, or NaN for both when `x` isn't finite or its
/// magnitude is 2^63 or more (outside the range of `FSIN` and `FCOS`).
pub(super) fn sin_cos(x: f64) -> (f64, f64) {
    let magnitude = x.abs();

    if magnitude.is_nan() || magnitude >= RANGE {
        return (f64::NAN, f64::NAN);
    }

    // The sine rounds to x and the cosine to 1, also for signed zeros.
    if magnitude < TINY {
        return (x, 1.0);
    }

    let (quadrant, reduced) = reduce(magnitude);
    let (sin, cos) = match reduced {
        Reduced::Tiny(r) => (r, 1.0),
        Reduced::Fixed {
            magnitude,
            negative,
        } => {
            let (sin, cos) = sin_cos_fixed(magnitude);
            let sin = to_f64(sin);

            (if negative { -sin } else { sin }, to_f64(cos))
        }
    };
    let (sin, cos) = match quadrant {
        0 => (sin, cos),
        1 => (cos, -sin),
        2 => (-sin, -cos),
        _ => (-cos, sin),
    };

    (if x < 0.0 { -sin } else { sin }, cos)
}

enum Reduced {
    /// A reduced argument whose sine rounds to itself and whose cosine
    /// rounds to 1.
    Tiny(f64),

    /// A fixed-point reduced argument, up to about pi/4 in magnitude.
    Fixed { magnitude: u128, negative: bool },
}

/// Reduces a positive `x` (below 2^63) to `x - quadrant * HALF_PI`, exactly.
fn reduce(x: f64) -> (u32, Reduced) {
    let (mantissa, exponent) = split(x);

    if x < 0.75 {
        // x * 2^126 is an integer, as x >= 2^-33.
        let magnitude = u128::from(mantissa) << (exponent + FRACTION_BITS as i32);

        return (
            0,
            Reduced::Fixed {
                magnitude,
                negative: false,
            },
        );
    }

    // x * 2^65 is an integer below 2^128, as 0.75 <= x < 2^63.
    let scaled = u128::from(mantissa) << (exponent + 65);
    let mut quadrant = scaled / HALF_PI;
    let mut remainder = scaled % HALF_PI;
    let mut negative = false;

    if 2 * remainder > HALF_PI {
        quadrant += 1;
        remainder = HALF_PI - remainder;
        negative = true;
    }

    // `remainder` is in units of 2^-65 and below 2^65.
    let reduced = if remainder < 1 << 32 {
        let r = remainder as f64 / REMAINDER_SCALE;

        Reduced::Tiny(if negative { -r } else { r })
    } else {
        Reduced::Fixed {
            magnitude: remainder << (FRACTION_BITS - 65),
            negative,
        }
    };

    ((quadrant % 4) as u32, reduced)
}

/// Splits a positive finite `x` into `mantissa * 2^exponent`.
fn split(x: f64) -> (u64, i32) {
    let bits = x.to_bits();
    let biased = ((bits >> 52) & 0x7ff) as i32;
    let fraction = bits & ((1 << 52) - 1);

    if biased == 0 {
        (fraction, -1074)
    } else {
        (fraction | (1 << 52), biased - 1075)
    }
}

/// The product of two fixed-point values.
fn multiply(a: u128, b: u128) -> u128 {
    let [a_low, a_high] = [a & u128::from(u64::MAX), a >> 64];
    let [b_low, b_high] = [b & u128::from(u64::MAX), b >> 64];
    let low = a_low * b_low;
    let middle = a_low * b_high + a_high * b_low;
    let high = a_high * b_high;

    // The full product is high * 2^128 + middle * 2^64 + low, shifted right by
    // 126 bits. `middle` can't overflow, as both values are below 2^127.
    let low_sum = (low >> 64) + (middle & u128::from(u64::MAX));

    (high << 2) + ((middle >> 64) << 2) + (low_sum >> 62)
}

/// The sine and cosine of a fixed-point value up to about pi/4, as
/// fixed-point values, with Taylor series.
fn sin_cos_fixed(x: u128) -> (u128, u128) {
    let square = multiply(x, x);
    let series = |first: u128, first_index: u128| {
        let mut term = first;
        let mut sum = first;
        let mut index = first_index;
        let mut subtract = true;

        while term != 0 {
            term = multiply(term, square) / ((index + 1) * (index + 2));
            index += 2;

            if subtract {
                sum -= term;
            } else {
                sum += term;
            }

            subtract = !subtract;
        }

        sum
    };

    (series(x, 1), series(ONE, 0))
}

/// Rounds a positive fixed-point value with more than 64 significant bits to
/// 64 significant bits, like an x87 register, and then to f64.
fn to_f64(value: u128) -> f64 {
    let length = 128 - value.leading_zeros();
    debug_assert!(length > 64, "{value} has only {length} significant bits");

    let shift = length - 64;
    let mantissa = round_shift(value, shift);
    let exponent = -(FRACTION_BITS as i32) + shift as i32;
    let mantissa = round_shift(mantissa, 11);

    libm::ldexp(mantissa as f64, exponent + 11)
}

/// Shifts `value` right by `shift` bits, rounding to nearest, ties to even.
fn round_shift(value: u128, shift: u32) -> u128 {
    let truncated = value >> shift;
    let remainder = value & ((1 << shift) - 1);
    let half = 1 << (shift - 1);

    if remainder > half || (remainder == half && truncated & 1 == 1) {
        truncated + 1
    } else {
        truncated
    }
}

#[cfg(test)]
mod tests {
    use super::sin_cos;
    use std::f64::consts::PI;

    #[test]
    fn multiples_of_right_angles() {
        let radians = |degrees: f64| degrees * (PI / 180.0);

        assert_eq!(sin_cos(radians(90.0)).1, 6.123031769111886e-17);
        assert_eq!(sin_cos(radians(180.0)).0, 1.2246063538223773e-16);
        assert_eq!(sin_cos(radians(270.0)).1, -1.836909530733566e-16);
    }

    #[test]
    fn limits() {
        assert!(sin_cos(9_223_372_036_854_775_808.0).0.is_nan());
        assert!(sin_cos(-9_223_372_036_854_775_808.0).1.is_nan());
        assert!(!sin_cos(9_223_372_036_854_774_784.0).0.is_nan());
        assert_eq!(sin_cos(-0.0).0.to_bits(), (-0.0f64).to_bits());
        assert_eq!(sin_cos(0.0), (0.0, 1.0));
    }

    #[test]
    fn large_arguments() {
        assert_eq!(sin_cos(4.0e18), (0.46155776454899206, 0.8871101566234811));
    }

    #[test]
    fn third_quadrant() {
        assert_eq!(sin_cos(5.0), (-0.9589242746631385, 0.28366218546322625));
    }

    #[test]
    fn rounded_to_64_bits_first() {
        // Rounding the exact values straight to f64 would give
        // -0.09280473014362166 and -0.8545902661740753.
        assert_eq!(sin_cos(83.34514378607454).1, -0.09280473014362167);
        assert_eq!(sin_cos(11.541609295193263).0, -0.8545902661740754);
    }
}
