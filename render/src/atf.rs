use byteorder::{BigEndian, ByteOrder, ReadBytesExt};
use num_derive::FromPrimitive;
use num_traits::FromPrimitive;

use crate::backend::Context3DTextureFormat;

pub struct ATFTexture {
    pub width: u32,
    pub height: u32,
    pub cubemap: bool,
    pub format: ATFFormat,
    pub mip_count: u8,
    // A nested array of `[0..num_faces][0..mip_count]`, where each
    // entry is the texture data for that mip level and face. The mips
    // after the end of the data are missing.
    pub face_mip_data: Vec<Vec<ATFTextureData>>,
}

#[derive(Clone)]
pub enum ATFTextureData {
    Unknown(Vec<u8>),
    JpegXR(Vec<u8>),
    CompressedAlpha {
        jpegxr_alpha: Vec<u8>,
        dxt1_alpha_compressed: Vec<u8>,
        jpegxr_bgr: Vec<u8>,
        dxt5_rgb_compressed: Vec<u8>,
    },
    CompressedRawAlpha {
        dxt5: Vec<u8>,
        pvrtc: Vec<u8>,
        etc1: Vec<u8>,
        etc2: Vec<u8>,
    },
}

#[derive(FromPrimitive, Debug)]
pub enum ATFFormat {
    RGB888 = 0,
    RGBA8888 = 1,
    Compressed = 2,
    RawCompressed = 3,
    CompressedAlpha = 4,
    RawCompressedAlpha = 5,
    CompressedLossy = 0xc,
    CompressedLossyAlpha = 0xd,
}

impl ATFFormat {
    /// The format of the textures that a file of this format can be uploaded to.
    pub fn texture_format(&self) -> Context3DTextureFormat {
        match self {
            Self::RGB888 | Self::RGBA8888 => Context3DTextureFormat::Bgra,
            Self::Compressed | Self::RawCompressed | Self::CompressedLossy => {
                Context3DTextureFormat::Compressed
            }
            Self::CompressedAlpha | Self::RawCompressedAlpha | Self::CompressedLossyAlpha => {
                Context3DTextureFormat::CompressedAlpha
            }
        }
    }
}

#[derive(Debug, thiserror::Error)]
pub enum ATFError {
    #[error("ATF data is shorter than its length fields say, or too short to contain them")]
    DataTooShort,

    #[error("Invalid ATF data")]
    InvalidData,
}

impl ATFTexture {
    pub fn from_bytes(bytes: &[u8]) -> Result<Self, ATFError> {
        // Based on https://github.com/openfl/openfl/blob/develop/src/openfl/display3D/_internal/ATFReader.hx
        if bytes.len() < 6 {
            return Err(ATFError::DataTooShort);
        }

        if &bytes[..3] != b"ATF" {
            return Err(ATFError::InvalidData);
        }

        let (version, length, mut bytes) = if bytes.get(6) == Some(&0xFF) {
            let Some((header, rest)) = bytes.split_at_checked(12) else {
                return Err(ATFError::DataTooShort);
            };

            (header[7], BigEndian::read_u32(&header[8..]), rest)
        } else {
            let (header, rest) = bytes.split_at(6);

            (0, BigEndian::read_u24(&header[3..]), rest)
        };

        if length as usize > bytes.len() {
            return Err(ATFError::DataTooShort);
        }

        let Some((&[tdata, log_width, log_height, mip_count], rest)) = bytes.split_first_chunk()
        else {
            return Err(ATFError::InvalidData);
        };
        bytes = rest;

        let cubemap = (tdata >> 7) != 0;
        let format = ATFFormat::from_u8(tdata & 0x7f).ok_or(ATFError::InvalidData)?;

        if log_width > 12 || log_height > 12 {
            return Err(ATFError::InvalidData);
        }

        let width = 1 << log_width;
        let height = 1 << log_height;

        if mip_count == 0 {
            return Err(ATFError::InvalidData);
        }

        let num_faces = if cubemap { 6 } else { 1 };
        let mut face_mip_data = vec![vec![]; num_faces];

        // Data that ends before a record isn't an error, but its mip and the ones after it
        // are missing.
        'faces: for mip_data in &mut face_mip_data {
            for _ in 0..mip_count {
                let data = match format {
                    ATFFormat::RGB888 | ATFFormat::RGBA8888 => {
                        let Some(data) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };

                        ATFTextureData::JpegXR(data)
                    }
                    ATFFormat::CompressedAlpha => {
                        let Some(dxt1_alpha_compressed) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(jpegxr_alpha) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(dxt5_rgb_compressed) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(jpegxr_bgr) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };

                        for _ in 0..12 {
                            if read_record(&mut bytes, version)?.is_none() {
                                break 'faces;
                            }
                        }

                        ATFTextureData::CompressedAlpha {
                            jpegxr_alpha,
                            dxt1_alpha_compressed,
                            jpegxr_bgr,
                            dxt5_rgb_compressed,
                        }
                    }
                    ATFFormat::RawCompressedAlpha => {
                        let Some(dxt5) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(pvrtc) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(etc1) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };
                        let Some(etc2) = read_record(&mut bytes, version)? else {
                            break 'faces;
                        };

                        ATFTextureData::CompressedRawAlpha {
                            dxt5,
                            pvrtc,
                            etc1,
                            etc2,
                        }
                    }
                    _ => {
                        // All of the formats consist of a number of (u32_length, data[u32_length]) records.
                        // For now, we just combine them into a single buffer to allow parsing to succeed.
                        let num_records = match format {
                            ATFFormat::RawCompressed | ATFFormat::RawCompressedAlpha => 4,
                            ATFFormat::Compressed => 11,
                            ATFFormat::CompressedLossy => 12,
                            ATFFormat::CompressedLossyAlpha => 17,
                            ATFFormat::RGB888
                            | ATFFormat::RGBA8888
                            | ATFFormat::CompressedAlpha => unreachable!(),
                        };

                        let mut all_data = vec![];

                        for _ in 0..num_records {
                            let Some(data) = read_record(&mut bytes, version)? else {
                                break 'faces;
                            };
                            all_data.extend(data);
                        }

                        ATFTextureData::Unknown(all_data)
                    }
                };
                mip_data.push(data);
            }
        }

        Ok(ATFTexture {
            width,
            height,
            cubemap,
            format,
            mip_count,
            face_mip_data,
        })
    }
}

/// Reads the next length-prefixed record, or returns `None` when the data ends before
/// it or right after its length.
fn read_record(bytes: &mut &[u8], version: u8) -> Result<Option<Vec<u8>>, ATFError> {
    let length = if version == 0 {
        bytes.read_u24::<BigEndian>()
    } else {
        bytes.read_u32::<BigEndian>()
    };
    let Ok(length) = length else {
        return Ok(None);
    };

    if length != 0 && bytes.is_empty() {
        return Ok(None);
    }

    let Some((data, rest)) = bytes.split_at_checked(length as usize) else {
        return Err(ATFError::InvalidData);
    };
    *bytes = rest;

    Ok(Some(data.to_vec()))
}
