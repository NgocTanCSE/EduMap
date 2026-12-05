# Kế hoạch: Fill site các role + Fix chồng chéo FE — 2026-12-05

## 1. Trạng thái "fill site cho các role"

Đợt §38 đã làm: 5 dashboard riêng (School/Teacher/Sponsor/Moderator/Admin) +
config 6 role + dispatch. **Còn thiếu:**

| Role | Đã có | Thiếu |
|---|---|---|
| student | dashboard cũ (đầy đủ) | — |
| teacher | TeacherDashboard: học liệu, mentoring, học viên, chứng chỉ | **Trang làm việc riêng**: tạo/sửa học liệu, lịch mentoring |
| school | SchoolDashboard: học bổng, sự kiện, điểm GD, tuyển sinh | **Trang quản lý**: tạo học bổng, đăng sự kiện |
| sponsor | SponsorDashboard: nhu cầu, đã ghép, chiến dịch, tác động | **Trang**: đăng nhu cầu, xem ImpactMatch |
| moderator | ModeratorDashboard: chờ duyệt, báo cáo, bài viết | **Trang duyệt**: `/admin/content` **chưa tồn tại** (link chết!) |
| admin | AdminDashboard: user, sự kiện, học bổng, bài viết | — (đã có /admin/*) |

**Lỗi link chết phát hiện:** `ModeratorDashboard` trỏ `/admin/content` — trang này
**không tồn tại** (`ls app/admin/` chỉ có analytics, dashboard, data-quality,
question-gaps, reports, roles, users). Link 404.

Ngoài ra `role-dashboard.ts` trỏ `/library`, `/mentor`, `/impact-match`,
`/map?tool=...` — **đã verify tồn tại**.

## 2. Bản đồ chồng chéo (đo được)

### 2.1 Z-index không có scale, lộn xộn
Hiện dùng: `z-0`×4, `z-10`×28, `z-20`×9, `z-40`×5, `z-50`×16, `z-55`×2, `z-60`×4,
`z-90`×1, `z-100`×3. **Không có tài liệu scale** → đây là gốc của "chồng chéo hết".

### 2.2 Xung đột cụ thể tìm được

| # | Xung đột | Chi tiết | Hậu quả |
|---|---|---|---|
| A | **BottomNav `z-[55]` đè modal `z-50`** | 16 modal dùng `z-50` (apply scholarship, event, donate, resource-exchange, impact-match, community…) | Trên mobile, bottom nav **nằm trên** lớp phủ modal → bấm nhầm tab, modal bị che 52px dưới |
| B | **Toast `fixed bottom-4 right-4 z-50`** | đè BottomNav (52px) | Toast che tab "Trợ lý AI" |
| C | **DetailPopup `z-[90]` overlay + `z-[100]` panel** | cao hơn BottomNav đúng, nhưng **VoiceSearchPopup cũng `z-[100]`** | 2 lớp cùng z-100 → thứ tự phụ thuộc DOM |
| D | **MapMenu panel `z-[50]`** vs `map/page.tsx:156` AI panel `z-[100] w-96` | AI panel không có `max-w` mobile nhỏ hơn 95vw | 375px: panel 384px > 375px → tràn |
| E | **QuickDock `z-40`** dưới BottomNav `z-55` — đã đẩy lên nhưng **dashboard drawer `z-[60]`** | Drawer mở → đè nav (đúng), nhưng nav vẫn bấm được? Không, drawer `aside` không có overlay chặn dưới | Bấm nhầm nav khi drawer mở |
| F | **admin layout `z-[60]` menu button + `z-50` aside** | BottomNav `z-55` nằm giữa → menu button admin (z-60) nổi trên nav nhưng aside (z-50) **dưới nav** | Mobile admin: mở sidebar bị bottom nav đè |

### 2.3 Padding/spacing chồng
- `#app-content` có `pb-16 md:pb-0` (trừ `/map`) — nhưng các trang tự `h-dvh`/`min-h-dvh`
  (`ai-chat`, `offline-tutor`, `volunteer`, `career`) **không nhận** padding này →
  nội dung cuối bị BottomNav che.
- `VoiceSearchPopup` `bottom-20 sm:bottom-6` — trên mobile `bottom-20` = 80px, nav 52px → OK nhưng sát.

## 3. Task list

### Phase 1 — Z-index scale (nền tảng, sửa gốc chồng chéo)
- [ ] **Task 1**: Định nghĩa scale trong `globals.css` (CSS var) + ghi `AGENTS.md`:
  ```
  --z-base: 0; --z-content: 10; --z-sticky: 20; --z-dock: 40;
  --z-nav: 45; --z-overlay: 50; --z-modal: 60; --z-drawer: 70;
  --z-popover: 80; --z-toast: 90; --z-voice: 95; --z-debug: 100;
  ```
  Tailwind chưa hỗ trợ `z-[var(--z-nav)]` gọn — dùng class tiện ích
  `.z-nav { z-index: 45 }` … trong `@layer utilities`.
  AC: có 12 class `.z-*` dùng được; `tailwind.config` không cần đổi.
  Files: `frontend/app/globals.css` — **S**

- [ ] **Task 2**: Áp scale — đổi `z-[55]`→`z-nav` (BottomNav), `z-50` modal→`z-modal`,
  `z-[90]/[100]`→`z-toast`/`z-voice`, `z-[60]` drawer→`z-drawer`, QuickDock `z-40`→`z-dock`.
  AC: BottomNav **dưới** mọi modal/overlay; toast trên tất cả; không còn z lạ.
  Files: `BottomNav.tsx`, `Toast.tsx`, `QuickDock.tsx`, `DetailPopup.tsx`,
  `VoiceSearchPopup.tsx`, `DashboardDrawer.tsx`, `admin/layout.tsx`,
  `map/page.tsx`, 16 trang có modal — **L** (tách 2-3 lượt)

### Checkpoint 1
- [ ] Mobile: mở modal khi bottom nav hiện → nav bị phủ, đóng modal → nav trở lại
- [ ] Toast hiện trên nav

### Phase 2 — Layout full-height + padding
- [ ] **Task 3**: Trang `h-dvh`/`min-h-dvh` (`ai-chat`, `offline-tutor`, `volunteer`,
  `career`) — trừ `100dvh` cho bottom nav trên mobile:
  `h-dvh` → `h-[calc(100dvh-4rem)] md:h-dvh` (hoặc bọc `pb-16`).
  AC: nội dung cuối (composer chat, nút cuối list) không bị nav che.
  Files: `ai-chat/page.tsx`, `offline-tutor/page.tsx`, `volunteer/page.tsx`,
  `career/page.tsx` — **M**

- [ ] **Task 4**: `map/page.tsx:156` AI panel `w-96 max-w-[95vw]` — trên 375px vẫn
  tràn (384px). Đổi `w-[min(24rem,calc(100vw-1rem))]`.
  AC: panel không tràn ở 360px. Files: `map/page.tsx` — **XS**

- [ ] **Task 5**: admin mobile: `aside` `z-50` → `z-drawer` + thêm overlay chặn
  khi `navOpen`; menu button `z-[60]` giữ trên.
  AC: mở sidebar admin trên mobile phủ toàn màn, không bấm được BottomNav.
  Files: `admin/layout.tsx` — **S**

- [ ] **Task 6**: `DashboardDrawer` — thêm overlay trong suốt (`z-overlay`) chặn
  tương tác BottomNav khi mở.
  AC: drawer mở → không bấm được nav. Files: `DashboardDrawer.tsx` — **S**

### Checkpoint 2
- [ ] 375px: `/ai-chat`, `/map`, `/admin`, `/dashboard` không che/không tràn

### Phase 3 — Fill site cho role (trang làm việc)
- [ ] **Task 7**: Tạo `/admin/content` (trang duyệt nội dung cho moderator) — **link
  chết hiện tại**. Danh sách pending (event/campaign/scholarship) + nút duyệt/từ chối.
  Dùng `GET /api/admin/content/pending?type=` + action update. Nếu action update
  chưa có → hiện read-only + ghi rõ "duyệt qua BE".
  AC: link trong ModeratorDashboard hết 404; trang render danh sách thật.
  Files: `app/admin/content/page.tsx` (mới) — **M**

- [ ] **Task 8**: Trang làm việc cho school: `/school` (quản lý học bổng của trường +
  sự kiện). Nếu chưa có API riêng theo org → dùng scholarship/events service hiện có
  với filter, hoặc ghi rõ read-only.
  AC: school role có 1 trang quản lý dùng được, không bịa dữ liệu.
  Files: `app/school/page.tsx` (mới) + thêm vào `feature-catalog` — **M**

- [ ] **Task 9**: Trang làm việc cho teacher: `/teacher` (học liệu của tôi + lịch mentoring).
  AC: teacher role có trang quản lý. Files: `app/teacher/page.tsx` (mới) — **M**

- [ ] **Task 10**: Trang làm việc cho sponsor: `/sponsor` (nhu cầu + đã ghép + tác động).
  AC: sponsor role có trang. Files: `app/sponsor/page.tsx` (mới) — **M**

### Checkpoint 3 (final)
- [ ] 5 role đều có dashboard + ít nhất 1 trang hành động
- [ ] Không link chết; build + deploy xanh
- [ ] Test trên mobile 375px và desktop

## 4. Rủi ro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Đổi z-index hàng loạt → che nhầm thứ khác | Cao | Làm theo scale cố định, test từng modal; mỗi phase commit riêng |
| Task 2 đụng 16+ file | Cao | Tách 2 lượt (modal nhóm 1, nhóm 2); chỉ đổi class z, không đổi gì khác |
| Trang role mới thiếu API theo-org | Trung | Read-only + empty state; không bịa; ghi rõ nợ BE |
| `/admin/content` action duyệt chưa có ở BE | Trung | Read-only trước, nêu rõ cần BE |

## 5. Open questions
1. **Fill site**: read-only trước (nhanh, không bịa) hay cần full CRUD (yêu cầu thêm API BE)?
2. **Z-index**: đồng ý scale 12 bậc ở Task 1? (đây là gốc của mọi chồng chéo)
3. `/school`, `/teacher`, `/sponsor` — thêm vào bottom nav (7 mục) hay chỉ trong QuickDock?
