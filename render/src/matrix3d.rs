use crate::matrix::Matrix;
use std::iter::zip;
use swf::Twips;

mod x87;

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

impl MathPlatform {
    /// The platform Ruffle runs on.
    pub fn host() -> Self {
        cfg_select! {
            target_os = "windows" => Self::Windows,
            _ => Self::Unix,
        }
    }

    /// Splits a matrix into its translation, rotation and scale components,
    /// as `Matrix3D.decompose` returns them in `Vector3D`s, with the rotation
    /// in `orientation`, like `decompose` in Flash Player for this platform.
    ///
    /// Flash Player's results match removing any skew by orthonormalizing the
    /// columns at f32 precision (Gram-Schmidt), with the lengths of the columns
    /// only using their X, Y and Z components, but the projections onto the
    /// previous columns using their W components too. On Windows, the dot and
    /// cross products are calculated at f64 precision.
    pub fn decompose_matrix(self, matrix: &Matrix3D, orientation: Orientation3D) -> [[f64; 4]; 3] {
        let raw = matrix.raw_data;
        let translation = [raw[12], raw[13], raw[14]].map(f64::from);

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
        let mut scale = [scale_x, scale_y, scale_z].map(|s| {
            if (f64::from(s) - 1.0).abs() < 0.001 {
                1.0
            } else {
                f64::from(s)
            }
        });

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
            [translation_x, translation_y, translation_z, 0.0],
            rotation.map(|v| f64::from(v as f32)),
            [scale_x, scale_y, scale_z, 0.0],
        ]
    }

    /// Builds a matrix from its translation, rotation and scale components,
    /// as read from the `Vector3D`s passed to `Matrix3D.recompose`, like
    /// `recompose` in Flash Player for this platform. Returns `None` for
    /// quaternions that aren't unit ones (or aren't finite).
    pub fn recompose_matrix(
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
    pub fn rotation_matrix(self, radians: f64, axis: [f64; 3]) -> Matrix3D {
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
        // angle, not by `sqrt(1 - w * w)`, which differ when w is -1.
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
    /// Flash Player for Linux and macOS's results match glibc's f64
    /// functions (here those of the `libm` crate, so that the results don't
    /// depend on the host). Flash Player for Windows' results match the x87
    /// `FSIN` and `FCOS` instructions, which differ for large angles and
    /// close to multiples of pi/2, and return NaN from 2^63 on.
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

/// A value of `flash.geom.Orientation3D`: how `Matrix3D.recompose` and
/// `decompose` represent a rotation.
#[derive(Copy, Clone, Debug)]
pub enum Orientation3D {
    /// Rotations around the X, Y and Z axes in radians, applied in this
    /// order.
    EulerAngles,

    /// An axis `[x, y, z]` and an angle in radians.
    AxisAngle,

    /// A unit quaternion `[x, y, z, w]`.
    Quaternion,
}

/// The transformation matrix for 3D used by Flash display objects.
#[derive(Copy, Clone, Debug, PartialEq)]
pub struct Matrix3D {
    /// 4x4 matrix elements.
    pub raw_data: [f32; 16],
}

impl Matrix3D {
    pub const IDENTITY: Self = Self {
        raw_data: [
            1.0, 0.0, 0.0, 0.0, //
            0.0, 1.0, 0.0, 0.0, //
            0.0, 0.0, 1.0, 0.0, //
            0.0, 0.0, 0.0, 1.0,
        ],
    };

    pub fn scale(x: f32, y: f32, z: f32) -> Self {
        Self {
            raw_data: [
                x, 0.0, 0.0, 0.0, //
                0.0, y, 0.0, 0.0, //
                0.0, 0.0, z, 0.0, //
                0.0, 0.0, 0.0, 1.0,
            ],
        }
    }

    pub fn translate(x: f32, y: f32, z: f32) -> Self {
        Self {
            raw_data: [
                1.0, 0.0, 0.0, 0.0, //
                0.0, 1.0, 0.0, 0.0, //
                0.0, 0.0, 1.0, 0.0, //
                x, y, z, 1.0,
            ],
        }
    }

    pub fn from_matrix(matrix: Matrix) -> Self {
        Self {
            raw_data: [
                // 1st column
                matrix.a,
                matrix.b,
                0.0,
                0.0,
                // 2nd column
                matrix.c,
                matrix.d,
                0.0,
                0.0,
                // 3rd column
                0.0,
                0.0,
                1.0,
                0.0,
                // 4th column
                matrix.tx.to_pixels() as f32,
                matrix.ty.to_pixels() as f32,
                0.0,
                1.0,
            ],
        }
    }

    pub fn to_matrix(self) -> Matrix {
        Matrix {
            a: self.raw_data[0],
            b: self.raw_data[1],
            c: self.raw_data[4],
            d: self.raw_data[5],
            tx: Twips::from_pixels(self.raw_data[12] as f64),
            ty: Twips::from_pixels(self.raw_data[13] as f64),
        }
    }

    pub fn transpose_in_place(&mut self) {
        self.raw_data.swap(1, 4);
        self.raw_data.swap(2, 8);
        self.raw_data.swap(3, 12);
        self.raw_data.swap(6, 9);
        self.raw_data.swap(7, 13);
        self.raw_data.swap(11, 14);
    }

    pub fn determinant(&self) -> f32 {
        let m = &self.raw_data;

        /// The determinant of a 3x3 matrix, stored in column-major order.
        fn determinant_3x3(m: [f32; 9]) -> f32 {
            m[0] * (m[4] * m[8] - m[7] * m[5]) - m[3] * (m[1] * m[8] - m[7] * m[2])
                + m[6] * (m[1] * m[5] - m[4] * m[2])
        }

        // When projection is 0, Flash ignores translation, suggesting there is
        // a fast path here.
        if m[3] == 0.0 && m[7] == 0.0 && m[11] == 0.0 {
            // This is equivalent to doing a Laplace expansion over the last
            // column, but considering only the last row is non-zero, we can
            // skip other rows.
            //
            // Usually we'd calculate the determinant of the inner 3x3 matrix
            // and multiply by the last element, but Flash appears to factor the
            // last element into the formula (observable when it's +-Infinity).
            determinant_3x3([
                m[0],
                m[1],
                m[2] * m[15],
                m[4],
                m[5],
                m[6] * m[15],
                m[8],
                m[9],
                m[10] * m[15],
            ])
        } else {
            // Based on the condition above, it looks like we should do the
            // Laplace expansion over the last column, but that's not what
            // happens. This is observable when using +-Infinity in a dense
            // matrix; infinities are preserved only in the first row, which
            // means that no two infinities are subtracted in the expression,
            // suggesting we should do the Laplace expansion over that row.
            let det0 = determinant_3x3([m[5], m[6], m[7], m[9], m[10], m[11], m[13], m[14], m[15]]);
            let det4 = determinant_3x3([m[1], m[2], m[3], m[9], m[10], m[11], m[13], m[14], m[15]]);
            let det8 = determinant_3x3([m[1], m[2], m[3], m[5], m[6], m[7], m[13], m[14], m[15]]);
            let det12 = determinant_3x3([m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11]]);
            m[0] * det0 - m[4] * det4 + m[8] * det8 - m[12] * det12
        }
    }

    pub fn invert(&self) -> Option<Self> {
        let d = self.determinant();
        let invertible = d.abs() > 0.00000000001;

        if !invertible {
            return None;
        }

        let d = 1.0 / d;

        let m = self.raw_data;
        let m11 = m[0];
        let m21 = m[4];
        let m31 = m[8];
        let m41 = m[12];
        let m12 = m[1];
        let m22 = m[5];
        let m32 = m[9];
        let m42 = m[13];
        let m13 = m[2];
        let m23 = m[6];
        let m33 = m[10];
        let m43 = m[14];
        let m14 = m[3];
        let m24 = m[7];
        let m34 = m[11];
        let m44 = m[15];

        #[rustfmt::skip]
        let raw_data = [
             d * (m22 * (m33 * m44 - m43 * m34) - m32 * (m23 * m44 - m43 * m24) + m42 * (m23 * m34 - m33 * m24)),
            -d * (m12 * (m33 * m44 - m43 * m34) - m32 * (m13 * m44 - m43 * m14) + m42 * (m13 * m34 - m33 * m14)),
             d * (m12 * (m23 * m44 - m43 * m24) - m22 * (m13 * m44 - m43 * m14) + m42 * (m13 * m24 - m23 * m14)),
            -d * (m12 * (m23 * m34 - m33 * m24) - m22 * (m13 * m34 - m33 * m14) + m32 * (m13 * m24 - m23 * m14)),
            -d * (m21 * (m33 * m44 - m43 * m34) - m31 * (m23 * m44 - m43 * m24) + m41 * (m23 * m34 - m33 * m24)),
             d * (m11 * (m33 * m44 - m43 * m34) - m31 * (m13 * m44 - m43 * m14) + m41 * (m13 * m34 - m33 * m14)),
            -d * (m11 * (m23 * m44 - m43 * m24) - m21 * (m13 * m44 - m43 * m14) + m41 * (m13 * m24 - m23 * m14)),
             d * (m11 * (m23 * m34 - m33 * m24) - m21 * (m13 * m34 - m33 * m14) + m31 * (m13 * m24 - m23 * m14)),
             d * (m21 * (m32 * m44 - m42 * m34) - m31 * (m22 * m44 - m42 * m24) + m41 * (m22 * m34 - m32 * m24)),
            -d * (m11 * (m32 * m44 - m42 * m34) - m31 * (m12 * m44 - m42 * m14) + m41 * (m12 * m34 - m32 * m14)),
             d * (m11 * (m22 * m44 - m42 * m24) - m21 * (m12 * m44 - m42 * m14) + m41 * (m12 * m24 - m22 * m14)),
            -d * (m11 * (m22 * m34 - m32 * m24) - m21 * (m12 * m34 - m32 * m14) + m31 * (m12 * m24 - m22 * m14)),
            -d * (m21 * (m32 * m43 - m42 * m33) - m31 * (m22 * m43 - m42 * m23) + m41 * (m22 * m33 - m32 * m23)),
             d * (m11 * (m32 * m43 - m42 * m33) - m31 * (m12 * m43 - m42 * m13) + m41 * (m12 * m33 - m32 * m13)),
            -d * (m11 * (m22 * m43 - m42 * m23) - m21 * (m12 * m43 - m42 * m13) + m41 * (m12 * m23 - m22 * m13)),
             d * (m11 * (m22 * m33 - m32 * m23) - m21 * (m12 * m33 - m32 * m13) + m31 * (m12 * m23 - m22 * m13)),
        ];

        Some(Self { raw_data })
    }

    pub fn multiply(&self, rhs: &Self) -> Self {
        let lhs = &self.raw_data;
        let rhs = &rhs.raw_data;
        let mut result = [0.0; 16];

        for column in 0..4 {
            for row in 0..4 {
                result[column * 4 + row] = lhs[row] * rhs[column * 4]
                    + lhs[4 + row] * rhs[column * 4 + 1]
                    + lhs[8 + row] * rhs[column * 4 + 2]
                    + lhs[12 + row] * rhs[column * 4 + 3];
            }
        }

        Self { raw_data: result }
    }

    pub fn tz(&self) -> f32 {
        self.raw_data[14]
    }
    pub fn set_tz(&mut self, tz: f32) {
        self.raw_data[14] = tz;
    }
}
