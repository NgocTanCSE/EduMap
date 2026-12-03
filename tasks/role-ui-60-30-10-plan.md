# Kế hoạch: UI theo vai trò + hệ màu 60/30/10 (2026-12-03)

## Design Read

> Dashboard đa vai trò (student/school/teacher/sponsor/moderator/admin), ngôn ngữ
> **analytics dashboard** theo reference "Code & Chill" (`Retail store sales dashboard`,
> `#dashboard #analytics #dataviz #uianimation`): card-based, số liệu lớn font-mono,
> chart inline, micro-animation có mục đích, nền tĩnh + accent rõ.
> Dials: `DESIGN_VARIANCE 5` (dashboard = tin cậy, không art-chaos) / `MOTION_INTENSITY 4`
> (hover + enter, không scroll-hijack) / `VISUAL_DENSITY 5` (card-grid, dữ liệu vừa phải).

Chủ repo chốt: **student giữ nguyên bố cục** — chỉ chỉnh màu + dark mode + tỉ lệ 60/30/10
+ 3 màu chính.

## 1. Hiện trạng (đo được)

- `DashboardContent.tsx` (350 dòng) **không phân role** — mọi role thấy cùng dashboard
  (welcome card, profile card, EduMap Pass, 4 stat cards, mentoring list, AI insight).
- `PersonalHub.tsx` có tabs (hoạt động/chứng chỉ/lưu trữ/thông báo) — cũng role-agnostic.
- **Màu hardcode lẫn token** (11 chỗ): `bg-amber-500` ×5, `border-amber-500` ×3,
  `text-amber-700` ×2, `bg-emerald-600` ×2, `text-emerald-*` ×4, `bg-emerald-500` ×1.
  Đây là 2 accent phụ (amber = AI Insight, emerald = trạng thái) cộng `--primary` (terracotta).
- Theme hiện tại:
  - Light: `--background 40 25% 93%` (kem), `--primary 13 67.5% 62.5%` (terracotta), `--accent 158 54% 28%` (xanh lá đậm)
  - Dark: `--background 36 12% 7%`, `--primary 38 88% 54%` (hổ phách), `--accent 152 48% 55%`
  - → Light và dark **đổi hẳn sắc thái primary** (terracotta ↔ amber), không phải cùng
    brand color. Cũng lẫn 3 accent (primary + emerald + amber).

## 2. Hệ màu 60/30/10 (3 màu chính)

Đề xuất **giữ bản sắc hiện tại** nhưng chuẩn hoá:

| Tỉ lệ | Token | Vai trò | Sắc |
|---|---|---|---|
| **60%** | `--background` / `--card` | nền, khoảng trắng | kem ấm (light) / than ấm (dark) |
| **30%** | `--secondary` / `--muted` / `--border` | khối phụ, viền, chip | kem đậm hơn 1 bậc / than sáng hơn 1 bậc |
| **10%** | `--primary` | CTA, số liệu nhấn, icon active | **một** terracotta (light & dark cùng hue) |
| (0, phụ trợ) | `--accent` | chỉ trạng thái thành công (đã verify) | xanh lá, dùng ≤2% |

Đổi chính: **bỏ 2 accent tự phát** (`amber-500` cho AI Insight → dùng `--primary/10`;
`emerald-600` → `--accent`), để `--primary` giữ **cùng hue ở cả 2 mode** (dark chỉ tăng
lightness cho tương phản AA, không đổi sang amber).

## 3. Task list

### Phase 1 — Token hoá màu (không đổi bố cục)
- [ ] **Task 1**: `globals.css` — dark mode primary giữ hue terracotta (hiện 38 88% 54% = amber
  → `13 72% 62%` sáng hơn để đạt AA trên nền than), thêm `--accent` = xanh verify dùng chung,
  thêm `--info`/`--success`/`--warning` semantic token
  - AC: light & dark primary cùng hue (13); không còn 2 accent lẫn
  - Files: `frontend/app/globals.css`
  - Size: XS

- [ ] **Task 2**: `DashboardContent.tsx` + `PersonalHub.tsx` + 4 component Personal* —
  thay `amber-*`/`emerald-*` hardcode bằng token (`text-primary`, `bg-accent/10`, …)
  - AC: `grep -c "amber-\|emerald-" component/dashboard/*.tsx` = 0; visual hierarchy giữ nguyên
  - Files: 6 file trong `components/dashboard/`
  - Size: M

### Checkpoint 1
- [ ] FE parse OK · không còn hardcode palette ngoài token · screenshot 2 mode

### Phase 2 — Dashboard theo vai trò
- [ ] **Task 3**: Tạo `src/lib/role-dashboard.ts` — map role → cấu hình dashboard
  (title, subtitle, stat card set, CTA chính, panel phụ)
  ```
  student   → stats học tập + mentoring + AI insight (GIỮ NGUYÊN như hiện tại)
  teacher   → stats tài liệu/mentoring/khoá học; CTA "Tạo tài liệu", "Lịch mentoring"
  school    → stats điểm trường/học bổng/sự kiện/tuyển sinh; CTA "Quản lý học bổng"
  sponsor   → stats nhu cầu tài trợ/đã tài trợ/tác động; CTA "ImpactMatch", "Resource Exchange"
  moderator → stats nội dung chờ duyệt/báo cáo; CTA "Duyệt nội dung"
  admin     → link sang /admin + stats hệ thống
  ```
  - AC: mỗi role có cấu hình riêng; student config = y hệt hiện tại
  - Files: `frontend/src/lib/role-dashboard.ts` (mới)
  - Size: S

- [ ] **Task 4**: `DashboardContent.tsx` đọc config theo `user.role`, render động
  (stat cards + CTA + panel); student path không đổi markup
  - AC: role khác student thấy nội dung đúng; student giống 100% baseline
  - Files: `frontend/components/dashboard/DashboardContent.tsx`
  - Size: M

### Checkpoint 2
- [ ] 6 role render đúng · student không regression · parse OK

### Phase 3 — Motion + polish (theo video reference)
- [ ] **Task 5**: micro-animation có mục đích: stat number count-up (Motion `useMotionValue`),
  card enter stagger (`whileInView`), hover lift `-translate-y-0.5`; tôn trọng
  `prefers-reduced-motion`
  - AC: có motion thật, không `window.addEventListener('scroll')`, reduced-motion → static
  - Files: `DashboardContent.tsx`, `components/ui/magic/` (nếu cần helper)
  - Size: M

- [ ] **Task 6**: Trang riêng cho school/sponsor/moderator (tuỳ chọn) — nếu dashboard
  chung đủ tốt thì bỏ task này
  - Size: L (tách sau)

### Checkpoint 3 (final)
- [ ] Deploy xanh · 6 role kiểm tra trên host · dark/light cả 2 đạt AA contrast

## 4. Rủi ro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Đổi `--primary` dark mode làm lệch toàn bộ app (không chỉ dashboard) | Trung | `--primary` dùng toàn app → phải kiểm `/map`, `/career`, admin. Giữ lightness đủ AA |
| Student dashboard bị regression khi refactor | Cao | Tách config: student = object y hệt hiện tại; so sánh diff markup |
| Motion làm chậm dashboard | Thấp | Chỉ transform/opacity, `whileInView once`, không loop |
| Role chưa có data thật (school/sponsor chưa có user nào) | Trung | Render empty state đẹp, không bịa số |

## 5. Open questions

1. **Dark mode primary**: giữ terracotta (thống nhất brand) hay giữ amber hiện tại (sáng hơn trên nền tối)?
2. **Có cần trang riêng** cho school/sponsor/moderator, hay dashboard chung đổi nội dung là đủ?
3. **Motion**: có muốn count-up số liệu + stagger card không (mất ~1 task), hay static cho an toàn?
