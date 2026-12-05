# Kế hoạch: Responsive cho web app (sau khi bỏ mobile native) — 2026-12-05

Bối cảnh: `mobile/` đã xoá (§39). Người dùng điện thoại **chỉ còn trình duyệt** →
web app phải tự lo toàn bộ trải nghiệm mobile. Không có app native fallback.

## 1. Hiện trạng đo được

Tốt:
- `viewport` có `width: device-width`, `initialScale: 1` (`app/layout.tsx:14-19`).
- Breakpoints dùng rộng rãi: `sm:` 357 chỗ, `md:` 113, `lg:` 76, `xl:` 33.
- `MapMenu` panel đã clamp `max-w-[calc(100vw_-_3.5rem)]`.
- `QuickDock` đã có `max-w-[calc(100vw-1.5rem)]` + clamp theo panel map.
- Không có `grid-cols-N` (N≥3) nào **hoàn toàn** thiếu breakpoint ở trang chính.
- `analytics/trends` đã có `overflow-x-auto` + `min-w-[680px]` (đúng pattern).

**Lỗi thật cần sửa:**

| # | Vấn đề | Vị trí | Hệ quả |
|---|---|---|---|
| 1 | `maximumScale: 1` | `app/layout.tsx:18` | **Chặn pinch-zoom** — vi phạm WCAG 1.4.4 (Resize text), không đạt AA. Người dùng mobile không phóng to được chữ. |
| 2 | 3 bảng **thiếu wrapper `overflow-x-auto`** | `admin/users`, `admin/data-quality`, `admin/reports` | Bảng 5–7 cột tràn ngang toàn trang trên mobile → layout vỡ, cuộn ngang cả page |
| 3 | `grid-cols-3` không breakpoint ở 8 chỗ | `donate/campaign/[id]`, `admin/data-quality`, `impact`, `language-bridge`, `map`, 3 map tools | Trên 360–390px, 3 cột × nội dung dài → chữ bị ép/nhỏ, khó đọc |
| 4 | Touch target < 44px | `microkit/FocusInput` (h-6 w-6) | Nút xoá khó bấm trên mobile (khuyến nghị Apple 44×44) |
| 5 | `text-[8px]`/`[9px]` | `impact` (12 chỗ), `profile`, `map`, … | Chữ không đọc được trên mobile |

## 2. Task list

### Phase 1 — Sửa lỗi chặn (blocking)
- [ ] **Task 1**: `app/layout.tsx` — bỏ `maximumScale: 1` (cho pinch-zoom).
  Giữ `width: device-width`, `initialScale: 1`.
  AC: zoom được trên mobile; Lighthouse a11y không còn lỗi "zoom disabled".
  Files: `frontend/app/layout.tsx` — **XS**

- [ ] **Task 2**: Bọc 3 bảng trong `overflow-x-auto` (pattern của `analytics/trends`:
  wrapper `overflow-x-auto` + `table min-w-[Npx]`).
  AC: bảng cuộn trong khung riêng, không đẩy trang ngang.
  Files: `app/admin/users/page.tsx`, `app/admin/data-quality/page.tsx`,
  `app/admin/reports/page.tsx` — **S**

### Checkpoint 1
- [ ] FE type-check + build xanh
- [ ] Mobile 375px: `/admin/users`, `/admin/reports` không tràn ngang document

### Phase 2 — Grid + typography mobile
- [ ] **Task 3**: 8 chỗ `grid-cols-3` → `grid-cols-2 sm:grid-cols-3` (hoặc
  `grid-cols-1 min-[420px]:grid-cols-3` cho block số liệu ngắn).
  AC: 360px không có cột < 100px; desktop không đổi.
  Files: `donate/campaign/[id]`, `admin/data-quality`, `impact`, `language-bridge`,
  `map/page.tsx`, `map/tools/{ResourceOptimizer,Green,ClimateGuardian}Tool` — **M**

- [ ] **Task 4**: `text-[8px]`/`[9px]` → tối thiểu `text-[10px]`, ưu tiên `text-[11px]`
  ở `impact/page.tsx` (12 chỗ) + 4 file lẻ. Không phá layout (chỉ tăng 1–2px).
  AC: không còn `text-[8px]`/`[9px]` trong app/; parse OK.
  Files: `app/impact/page.tsx`, `profile`, `map`, `certificates/verify/[code]`,
  `microkit/BlurGlideMenu`, `dashboard/DashboardContent` — **S**

### Checkpoint 2
- [ ] 375px + 768px + 1280px render đúng
- [ ] Không scroll ngang ở bất kỳ trang chính

### Phase 3 — Touch targets + polish
- [ ] **Task 5**: Touch target ≥ 40px cho nút icon-only (FocusInput h-6 → h-9 w-9
  trên mobile, giữ kích thước desktop nếu cần `sm:h-6 sm:w-6`).
  AC: mọi button icon có vùng bấm ≥ 40×40 (hoặc có padding bù).
  Files: `components/ui/microkit/FocusInput.tsx` (+ quét thêm) — **S**

- [ ] **Task 6**: Kiểm tra riêng các trang nặng: `/map` (panel + rail + popup),
  `/ai-chat` (bong bóng chat), `/dashboard` (role dashboards mới).
  AC: 375px không cắt nội dung; panel map dùng được; role dashboard 2 cột.
  Files: các file trên — **M**

## 3. Rủi ro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Sửa grid-cols làm desktop lệch | Trung | Chỉ thêm breakpoint, giữ giá trị desktop hiện tại |
| Bỏ maximumScale → một số input tự zoom trên iOS khi focus | Thấp | Đặt `font-size >= 16px` cho input trên mobile (iOS không zoom nếu ≥16px) |
| Bảng min-w quá lớn | Thấp | Chọn min-w theo số cột thực tế (users 720px, reports 640px) |

## 4. Open questions
1. Có cần **PWA installable** (manifest đã có) — thêm service worker + offline shell
   để bù việc mất app native không?
2. iOS auto-zoom khi focus input: có muốn tôi tăng `font-size` input mobile lên 16px?
3. Có cần bottom navigation bar cho mobile thay vì QuickDock FAB?
