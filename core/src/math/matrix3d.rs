use super::MathPlatform;
use super::x87;
use ruffle_macros::Avm2Enum;
use ruffle_render::matrix3d::Matrix3D;
use std::iter::zip;

/// A value of `flash.geom.Orientation3D`: how `Matrix3D.recompose` and
/// `decompose` represent a rotation.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Avm2Enum)]
pub enum Orientation3D {
    /// Rotations around the X, Y and Z axes in radians, applied in this
    /// order.
    #[avm2_variant("eulerAngles")]
    EulerAngles,

    /// An axis `[x, y, z]` and an angle in radians.
    #[avm2_variant("axisAngle")]
    AxisAngle,

    /// A quaternion `[x, y, z, w]`.
    #[avm2_variant("quaternion")]
    Quaternion,
}

impl MathPlatform {
    /// Splits a matrix into its translation, rotation and scale components,
    /// as `Matrix3D.decompose` returns them in `Vector3D`s, with the rotation
    /// in `orientation`, like `decompose` in Flash Player for this platform.
    ///
    /// Flash Player's results match removing skew from the columns with
    /// Gram-Schmidt at f32 precision, with the lengths of the columns only
    /// using their X, Y and Z components, but the projections onto the
    /// previous columns using their W components too, so the axes are only
    /// orthonormal when the W components are 0.
    ///
    /// On Windows, the dot and cross products and the quaternion's sums are
    /// calculated at f64 precision.
    pub(crate) fn decompose_matrix(
        self,
        matrix: &Matrix3D,
        orientation: Orientation3D,
    ) -> [[f64; 4]; 3] {
        let raw = matrix.raw_data;
        let translation = [raw[12], raw[13], raw[14]];

        let normalize = |v: [f32; 4], length: f32| {
            let inverse = 1.0 / length;

            v.map(|c| c * inverse)
        };

        let (columns, _) = raw.as_chunks::<4>();
        let [x_column, y_column, z_column] = [columns[0], columns[1], columns[2]];

        let scale_x = self.dot(&x_column[..3], &x_column[..3]).sqrt();
        let x_axis = normalize(x_column, scale_x);

        let xy = self.dot(&x_axis, &y_column);
        let y_axis: [f32; 4] = std::array::from_fn(|i| y_column[i] - xy * x_axis[i]);

        let scale_y = self.dot(&y_axis[..3], &y_axis[..3]).sqrt();
        let y_axis = normalize(y_axis, scale_y);

        let xz = self.dot(&x_axis, &z_column);
        let yz = self.dot(&y_axis, &z_column);

        let z_axis: [f32; 4] =
            std::array::from_fn(|i| z_column[i] - xz * x_axis[i] - yz * y_axis[i]);
        let scale_z = self.dot(&z_axis[..3], &z_axis[..3]).sqrt();
        let mut z_axis = normalize(z_axis, scale_z);

        // Scales close to 1 are reported as exactly 1, also before the Z scale
        // is negated for mirrored axes.
        let mut scale = [scale_x, scale_y, scale_z].map(snap_to_one);

        // The axes are only treated as mirrored when their triple product is
        // within 0.00001 of -1, which it might not be for mirrored axes when
        // the W components are used, or when a squared length is subnormal.
        let cross = self.cross(&y_axis, &z_axis);
        let triple_product = self.dot(&x_axis[..3], &cross);

        if triple_product > -1.00001 && triple_product < -0.99999 {
            scale[2] = -scale[2];
            z_axis = z_axis.map(|c| -c);
        }

        let axes = [x_axis, y_axis, z_axis].map(|[x, y, z, _]| [x, y, z]);

        let rotation = match orientation {
            Orientation3D::Quaternion => self.quaternion(axes).map(f64::from),
            Orientation3D::AxisAngle => self.axis_angle(axes),
            Orientation3D::EulerAngles => {
                let [x, y, z] = self.euler_angles(axes);

                [x, y, z, 0.0]
            }
        };
        let [translation_x, translation_y, translation_z] = translation;
        let [scale_x, scale_y, scale_z] = scale;

        // All results are rounded to f32.
        [
            [translation_x, translation_y, translation_z, 0.0].map(f64::from),
            rotation.map(|v| f64::from(v as f32)),
            [scale_x, scale_y, scale_z, 0.0].map(f64::from),
        ]
    }

    /// Builds a matrix from its translation, rotation and scale components,
    /// as read from the `Vector3D`s passed to `Matrix3D.recompose`, like
    /// `recompose` in Flash Player for this platform. Returns `None` for
    /// quaternions that aren't unit ones (or aren't finite).
    pub(crate) fn recompose_matrix(
        self,
        components: [[f64; 4]; 3],
        orientation: Orientation3D,
    ) -> Option<Matrix3D> {
        let [translation, rotation, scale] = components.map(|v| v.map(|f| f as f32));
        let [x, y, z, _] = rotation;
        let rotation = match orientation {
            Orientation3D::EulerAngles => self.euler_angles_matrix([x, y, z]),
            Orientation3D::Quaternion => self.quaternion_matrix(rotation)?,
            Orientation3D::AxisAngle => {
                // Like in Flash Player, the angle is scaled along with the axis.
                let [x, y, z, angle] = self.normalize_axis(rotation);

                self.axis_angle_matrix(angle.into(), [x, y, z])
            }
        };
        let [translation_x, translation_y, translation_z, _] = translation;
        let [scale_x, scale_y, scale_z, _] = scale;
        let translation = Matrix3D::translate(translation_x, translation_y, translation_z);
        let scale = Matrix3D::scale(scale_x, scale_y, scale_z);

        // The order of operations is observable when some of the components
        // aren't finite.
        Some(translation.multiply(&rotation.multiply(&scale)))
    }

    /// The matrix of a rotation by `radians` around `axis`, like
    /// `Matrix3D.appendRotation` and `prependRotation` (without a pivot
    /// point) in Flash Player for this platform.
    pub(crate) fn rotation_matrix(self, radians: f64, axis: [f64; 3]) -> Matrix3D {
        let [x, y, z] = axis.map(|f| f as f32);
        let [x, y, z, _] = self.normalize_axis([x, y, z, 0.0]);

        self.axis_angle_matrix(radians, [x, y, z])
    }

    /// The rotation as a quaternion `[x, y, z, w]`.
    fn quaternion(self, axes: [[f32; 3]; 3]) -> [f32; 4] {
        match self {
            Self::Unix => Self::quaternion_unix(axes),
            Self::Windows => Self::quaternion_windows(axes),
        }
    }

    /// Flash Player for Unix's results match calculating the quaternion at
    /// f32 precision.
    fn quaternion_unix(axes: [[f32; 3]; 3]) -> [f32; 4] {
        let [[m0, m1, m2], [m4, m5, m6], [m8, m9, m10]] = axes;
        let trace = m0 + m5 + m10;
        let half_sqrt = |v: f32| (v + 1.0).sqrt() / 2.0;

        if trace > 0.0 {
            let w = half_sqrt(trace);
            let k = 1.0 / (4.0 * w);

            [(m6 - m9) * k, (m8 - m2) * k, (m1 - m4) * k, w]
        } else if m0 >= m5 && m0 >= m10 {
            let x = half_sqrt(m0 - (m5 + m10));
            let k = 1.0 / (4.0 * x);

            [x, (m1 + m4) * k, (m8 + m2) * k, (m6 - m9) * k]
        } else if m5 >= m10 {
            let y = half_sqrt(m5 - (m0 + m10));
            let k = 1.0 / (4.0 * y);

            [(m1 + m4) * k, y, (m6 + m9) * k, (m8 - m2) * k]
        } else {
            let z = half_sqrt(m10 - (m0 + m5));
            let k = 1.0 / (4.0 * z);

            [(m8 + m2) * k, (m6 + m9) * k, z, (m1 - m4) * k]
        }
    }

    /// Flash Player for Windows' results match calculating each expression
    /// of [`MathPlatform::quaternion_unix`] at f64 precision, rounding the
    /// trace (but not the sums of the other branches), `w`, `k` and the
    /// results to f32.
    fn quaternion_windows(axes: [[f32; 3]; 3]) -> [f32; 4] {
        let [[m0, m1, m2], [m4, m5, m6], [m8, m9, m10]] = axes.map(|axis| axis.map(f64::from));
        let trace = (m0 + m5 + m10) as f32;
        let half_sqrt = |v: f64| ((v + 1.0).sqrt() / 2.0) as f32;
        let inverse = |v: f32| f64::from((1.0 / (4.0 * f64::from(v))) as f32);

        if trace > 0.0 {
            let w = half_sqrt(f64::from(trace));
            let k = inverse(w);

            [
                ((m6 - m9) * k) as f32,
                ((m8 - m2) * k) as f32,
                ((m1 - m4) * k) as f32,
                w,
            ]
        } else if m0 >= m5 && m0 >= m10 {
            let x = half_sqrt(m0 - (m5 + m10));
            let k = inverse(x);

            [
                x,
                ((m1 + m4) * k) as f32,
                ((m8 + m2) * k) as f32,
                ((m6 - m9) * k) as f32,
            ]
        } else if m5 >= m10 {
            let y = half_sqrt(m5 - (m0 + m10));
            let k = inverse(y);

            [
                ((m1 + m4) * k) as f32,
                y,
                ((m6 + m9) * k) as f32,
                ((m8 - m2) * k) as f32,
            ]
        } else {
            let z = half_sqrt(m10 - (m0 + m5));
            let k = inverse(z);

            [
                ((m8 + m2) * k) as f32,
                ((m6 + m9) * k) as f32,
                z,
                ((m1 - m4) * k) as f32,
            ]
        }
    }

    /// The rotation as an axis and an angle in radians `[x, y, z, angle]`,
    /// calculated at f64 precision from [`MathPlatform::quaternion`], with the
    /// `libm` crate so that the results don't depend on the host.
    fn axis_angle(self, axes: [[f32; 3]; 3]) -> [f64; 4] {
        let [x, y, z, w] = self.quaternion(axes).map(f64::from);
        let half_angle = libm::acos(w);
        // Flash Player's results match dividing by the sine of the half
        // angle, not by `sqrt(1 - w * w)`, which differ when w is -1, and
        // returning a zero axis when w is 1.
        let sin = libm::sin(half_angle);

        if sin == 0.0 {
            [0.0, 0.0, 0.0, 2.0 * half_angle]
        } else {
            [x / sin, y / sin, z / sin, 2.0 * half_angle]
        }
    }

    /// The rotation as Euler angles in radians, i.e. the rotation around the
    /// X axis, then the Y axis, then the Z axis, calculated with the `libm`
    /// crate so that the results don't depend on the host.
    fn euler_angles(self, axes: [[f32; 3]; 3]) -> [f64; 3] {
        let [[m0, m1, m2], [m4, m5, m6], [_, _, m10]] = axes;
        let [m0, m1, m2, m4, m5, m6, m10] = [m0, m1, m2, m4, m5, m6, m10].map(f64::from);
        let rotation_y = libm::asin(-m2);

        // When m2 is NaN or outside [-1, 1].
        if rotation_y.is_nan() {
            [libm::atan2(m4, m5), rotation_y, 0.0]
        } else {
            [libm::atan2(m6, m10), rotation_y, libm::atan2(m1, m0)]
        }
    }

    /// The sine and cosine of an angle in radians.
    ///
    /// Flash Player for Linux and macOS's results match those of the `libm`
    /// crate after rounding to f32, in all tested cases. Flash Player for
    /// Windows' results match the x87 `FSIN` and `FCOS` instructions, which
    /// differ for large angles and close to multiples of pi/2, and return NaN
    /// from 2^63 on.
    fn sin_cos(self, radians: f64) -> (f64, f64) {
        match self {
            Self::Unix => (libm::sin(radians), libm::cos(radians)),
            Self::Windows => x87::sin_cos(radians),
        }
    }

    /// The product of two f32 values, rounded to f32 on Unix.
    fn product(self, a: f32, b: f32) -> f64 {
        match self {
            Self::Unix => (a * b).into(),
            Self::Windows => f64::from(a) * f64::from(b),
        }
    }

    /// The rotation matrix of Euler angles in radians, i.e. a rotation around
    /// the X axis, then the Y axis, then the Z axis.
    ///
    /// Flash Player's results match calculating it at f32 precision, apart
    /// from the sines and cosines, which are calculated at f64 precision and
    /// rounded to f32.
    fn euler_angles_matrix(self, angles: [f32; 3]) -> Matrix3D {
        let [(sx, cx), (sy, cy), (sz, cz)] = angles.map(|angle| {
            let (sin, cos) = self.sin_cos(angle.into());

            (sin as f32, cos as f32)
        });
        let sy_cz = sy * cz;
        let sy_sz = sy * sz;

        #[rustfmt::skip]
        let raw_data = [
            cy * cz, cy * sz, -sy, 0.0,
            sx * sy_cz - cx * sz, sx * sy_sz + cx * cz, sx * cy, 0.0,
            cx * sy_cz + sx * sz, cx * sy_sz - sx * cz, cx * cy, 0.0,
            0.0, 0.0, 0.0, 1.0,
        ];

        Matrix3D { raw_data }
    }

    /// The rotation matrix of a quaternion `[x, y, z, w]`, or `None` if it
    /// isn't a unit one (or isn't finite).
    ///
    /// Flash Player's results match calculating it at f32 precision, except
    /// that on Windows, the squared length is calculated at f64 precision
    /// and rounded once, and so are the diagonal cells, from the f32 squares.
    fn quaternion_matrix(self, quaternion: [f32; 4]) -> Option<Matrix3D> {
        let [x, y, z, w] = quaternion;
        let length_squared = self.dot(&[w, x, y, z], &[w, x, y, z]);

        if !(0.99999..=1.00001).contains(&length_squared) {
            return None;
        }

        let diagonal = |a: f32, b: f32| {
            let [aa, bb] = [a * a, b * b];

            match self {
                Self::Unix => 1.0 - 2.0 * (aa + bb),
                Self::Windows => (1.0 - 2.0 * (f64::from(aa) + f64::from(bb))) as f32,
            }
        };

        #[rustfmt::skip]
        let raw_data = [
            diagonal(y, z), 2.0 * x * y + 2.0 * w * z, 2.0 * x * z - 2.0 * w * y, 0.0,
            2.0 * x * y - 2.0 * w * z, diagonal(x, z), 2.0 * y * z + 2.0 * w * x, 0.0,
            2.0 * x * z + 2.0 * w * y, 2.0 * y * z - 2.0 * w * x, diagonal(x, y), 0.0,
            0.0, 0.0, 0.0, 1.0,
        ];

        Some(Matrix3D { raw_data })
    }

    /// Normalizes the X, Y and Z components of a rotation axis: at f32
    /// precision, apart from the squared length on Windows, and with the
    /// inverse length calculated at f64 precision. The W component (the angle
    /// in `recompose`) is scaled along.
    fn normalize_axis(self, axis: [f32; 4]) -> [f32; 4] {
        let length_squared = self.dot(&axis[..3], &axis[..3]);

        if length_squared == 0.0 {
            return axis;
        }

        let inverse_length = (1.0 / f64::from(length_squared).sqrt()) as f32;

        axis.map(|c| c * inverse_length)
    }

    /// The matrix of a rotation by `radians` around a normalized `axis`.
    ///
    /// Flash Player's results match calculating it at f64 precision, apart
    /// from the products of the axis components on Unix, which are
    /// calculated at f32 precision.
    fn axis_angle_matrix(self, radians: f64, axis: [f32; 3]) -> Matrix3D {
        let [x, y, z] = axis;
        let [xx, yy, zz, xy, xz, yz] =
            [(x, x), (y, y), (z, z), (x, y), (x, z), (y, z)].map(|(a, b)| self.product(a, b));
        let [x, y, z] = axis.map(f64::from);
        let (sin, cos) = self.sin_cos(radians);
        let t = 1.0 - cos;

        #[rustfmt::skip]
        let raw_data = [
            xx * t + cos, xy * t + z * sin, xz * t - y * sin, 0.0,
            xy * t - z * sin, yy * t + cos, yz * t + x * sin, 0.0,
            xz * t + y * sin, yz * t - x * sin, zz * t + cos, 0.0,
            0.0, 0.0, 0.0, 1.0,
        ];

        Matrix3D {
            raw_data: raw_data.map(|f| f as f32),
        }
    }

    /// The dot product of two vectors, rounded to f32 once on Windows.
    fn dot(self, a: &[f32], b: &[f32]) -> f32 {
        match self {
            Self::Unix => zip(a, b).map(|(a, b)| a * b).sum(),
            Self::Windows => zip(a, b)
                .map(|(a, b)| f64::from(*a) * f64::from(*b))
                .sum::<f64>() as f32,
        }
    }

    /// The cross product of two vectors, with each component rounded to f32
    /// once on Windows.
    fn cross(self, a: &[f32], b: &[f32]) -> [f32; 3] {
        let component = |i: usize, j: usize| match self {
            Self::Unix => a[i] * b[j] - a[j] * b[i],
            Self::Windows => {
                (f64::from(a[i]) * f64::from(b[j]) - f64::from(a[j]) * f64::from(b[i])) as f32
            }
        };

        [component(1, 2), component(2, 0), component(0, 1)]
    }
}

/// Flash Player's results match reporting scales within 0.001 of 1 as
/// exactly 1.
fn snap_to_one(s: f32) -> f32 {
    if (s - 1.0).abs() < 0.001 { 1.0 } else { s }
}
