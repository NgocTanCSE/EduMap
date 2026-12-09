//! Nén ảnh trước khi lưu.
//!
//! Render free tier không có dữ liệu bền vững, nên ảnh người dùng tải lên phải
//! đi thẳng lên **Supabase Storage** (xem `storage.rs::upload_to_supabase`).
//! Trước khi gửi, ảnh raster được nén lại tại đây để:
//!
//!  * giảm băng thông/egress (Supabase free tier tính egress),
//!  * tránh file 8-10 MB từ điện thoại chụp trực tiếp,
//!  * chuẩn hoá kích thước tối đa để grid thẻ hiển thị đồng đều.
//!
//! Quy tắc:
//!  * Resize giữ tỉ lệ, cạnh dài ≤ `MAX_EDGE_PX` (mặc định 1600).
//!  * JPEG/WebP: nén lại (JPEG quality 82, WebP lossless = false).
//!  * PNG: giữ PNG (có alpha), chỉ resize.
//!  * GIF: giữ nguyên (động, nén frame sẽ hỏng animation).
//!  * SVG: bỏ qua hoàn toàn — nhẹ sẵn và là vector.
//!
//! Không bao giờ làm hỏng upload: lỗi giải mã/encode thì trả lại bytes gốc.

use image::{GenericImageView, ImageOutputFormat};
use std::io::Cursor;

/// Cạnh dài tối đa sau khi resize. Ảnh lớn hơn sẽ được thu nhỏ giữ tỉ lệ.
const MAX_EDGE_PX: u32 = 1600;
/// Chất lượng JPEG sau khi nén (1-100). 82 là điểm cân bằng quen thuộc.
const JPEG_QUALITY: u8 = 82;

/// Kết quả nén: bytes mới, phần mở rộng & MIME mới (có thể đổi, vd. png → jpg),
/// và cờ cho biết có thay đổi hay không.
pub struct Compressed {
    pub bytes: Vec<u8>,
    pub ext: String,
    pub mime: String,
    pub resized: bool,
    pub original_bytes: usize,
}

/// Định dạng ảnh cần nén, suy từ extension của tên file.
pub fn is_compressible(ext: &str) -> bool {
    matches!(ext, "jpg" | "jpeg" | "png" | "webp")
}

/// Nén `data`. Thất bại ở bất kỳ bước nào → trả nguyên dữ liệu vào.
pub fn compress_image(data: &[u8], ext: &str) -> Compressed {
    let original_bytes = data.len();
    let unchanged = || Compressed {
        bytes: data.to_vec(),
        ext: ext.to_string(),
        mime: mime_for(ext).to_string(),
        resized: false,
        original_bytes,
    };

    if !is_compressible(ext) {
        return unchanged();
    }

    let img = match image::load_from_memory(data) {
        Ok(img) => img,
        Err(e) => {
            tracing::warn!("image decode failed ({ext}): {e} — giữ nguyên bytes");
            return unchanged();
        }
    };

    let (w, h) = (img.width(), img.height());
    let longest = w.max(h);
    let (img, resized) = if longest > MAX_EDGE_PX {
        let scale = MAX_EDGE_PX as f32 / longest as f32;
        let nw = ((w as f32 * scale).round() as u32).max(1);
        let nh = ((h as f32 * scale).round() as u32).max(1);
        (img.resize(nw, nh, image::imageops::FilterType::Lanczos3), true)
    }
    else {
        (img, false)
    };

    // image 0.23 chỉ có encoder JPEG/PNG. PNG giữ PNG (có alpha); còn lại
    // (kể cả WebP) ghi ra JPEG chất lượng 82 — WebP gốc vẫn đọc được nhưng
    // encode ngược không hỗ trợ ở version này.
    let (format, new_ext) = match ext {
        "png" => (ImageOutputFormat::Png, "png"),
        _ => (ImageOutputFormat::Jpeg(JPEG_QUALITY), "jpg"),
    };

    let mut out = Cursor::new(Vec::new());
    let encoded = img.write_to(&mut out, format);

    match encoded {
        Ok(()) => {
            let bytes = out.into_inner();
            // Chỉ dùng bản nén khi thật sự nhỏ hơn (ảnh đã tối ưu có thể phình ra).
            if bytes.len() < original_bytes {
                Compressed {
                    bytes,
                    ext: new_ext.to_string(),
                    mime: mime_for(new_ext).to_string(),
                    resized,
                    original_bytes,
                }
            }
            else {
                tracing::debug!(
                    "compress made file bigger ({original_bytes} -> {}), keeping original",
                    bytes.len()
                );
                unchanged()
            }
        }
        Err(e) => {
            tracing::warn!("image re-encode failed ({ext}): {e} — giữ nguyên bytes");
            unchanged()
        }
    }
}

fn mime_for(ext: &str) -> &'static str {
    match ext {
        "jpg" | "jpeg" => "image/jpeg",
        "png" => "image/png",
        "webp" => "image/webp",
        "gif" => "image/gif",
        "svg" => "image/svg+xml",
        "pdf" => "application/pdf",
        _ => "application/octet-stream",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn non_image_passthrough() {
        let data = b"hello pdf";
        let out = compress_image(data, "pdf");
        assert_eq!(out.bytes, data);
        assert!(!out.resized);
    }

    #[test]
    fn huge_png_is_resized() {
        // 40x10 PNG phóng lên 2400x600 rồi nén: phải nhỏ lại và không lỗi.
        let img = image::DynamicImage::ImageRgb8(image::RgbImage::from_pixel(
            2400,
            600,
            image::Rgb([120, 90, 200]),
        ));
        let mut buf = Cursor::new(Vec::new());
        img.write_to(&mut buf, ImageOutputFormat::Png).unwrap();
        let out = compress_image(&buf.into_inner(), "png");
        assert!(out.resized, "ảnh 2400px phải bị resize");
        assert!(out.bytes.len() <= out.original_bytes);
    }

    #[test]
    fn corrupt_image_passthrough() {
        let data = b"not an image at all";
        let out = compress_image(data, "png");
        assert_eq!(out.bytes, data);
    }

    #[test]
    fn svg_not_touched() {
        let data = b"<svg xmlns='http://www.w3.org/2000/svg'/>";
        let out = compress_image(data, "svg");
        assert_eq!(out.bytes, data);
        assert_eq!(out.mime, "image/svg+xml");
    }
}
