# Kế hoạch: sửa lỗi hydration, form control, header trang (2026-12-11)

Dò từng trang, mỗi lỗi kèm file:line và nguyên nhân gốc.

## Bằng chứng đo được

### 1. React #418 / #423 — hydration mismatch (ảnh hưởng MỌI trang, không riêng /career/predictive)

`src/contexts/AuthContext.tsx:30`
```tsx
const [user, setUser] = useState<CurrentUser | null>(authService.getUser());
```
`authService.getUser()` đọc `localStorage` (auth.service.ts:40-58). Trên server
`typeof window === 'undefined'` → `null`. Trên client, constructor đã đọc
`localStorage` khi import module → trả về user thật. Vậy **HTML server render
user=null**, **lần render client đầu tiên user=<object>** → React #418
(hydration text/HTML không khớp) rồi #423 (lỗi khi phục hồi, chuyển sang render
client toàn bộ).

Vì `AuthProvider` bọc `AppLayout` (layout.tsx:56-61), mọi trang đều dính:
- `QuickDock` render avatar vs nút "Đăng nhập" (QuickDock.tsx:61,161-196)
- `BottomNav` render bộ nav theo role vs mặc định (BottomNav.tsx:102-103)
- `HubTabBar` lọc tab theo role vs không lọc (HubTabBar.tsx:17)

Đó là lý do /career/predictive báo lỗi dù trang đó chỉ render spinner: lỗi nằm
ở layout, không phải ở page.

Các trang còn đọc auth NGAY TRONG RENDER (cùng lớp lỗi):
| File:line | Đọc |
|---|---|
| `app/leaderboard/page.tsx:19` | `authService.getUser()` |
| `app/community/post/[id]/page.tsx:17` | `authService.getUser()` |
| `app/events/[id]/page.tsx:23` | `authService.isLoggedIn()` |
| `app/donate/campaign/[id]/page.tsx:29` | `authService.isLoggedIn()` |
| `app/internships/[id]/page.tsx:23` | `authService.isLoggedIn()` |
| `app/hackathon/[id]/page.tsx:58` | `authService.isLoggedIn()` |
| `app/scholarships/[id]/page.tsx:287` | `authService.isLoggedIn()` |
| `app/career/page.tsx:61` | `authService.isLoggedIn()` |
| `app/marketplace/products/page.tsx:87` | trong effect (OK) |

### 2. Dropdown lỗi (2 ảnh của chủ repo)

**Ảnh 1 — ô "Ngày (tùy chọn)" mất lịch chọn ngày.**
`components/map/tools/ClimateGuardianTool.tsx:157` dùng
`className="form-select"` cho `<input type="date">`. `form-select` có
`appearance-none` (globals.css:167) → Chrome tắt hoàn toàn calendar picker →
icon lịch bị gạch chéo. Đây chính là ảnh 1.

**Ảnh 2 — mũi tên che chữ ở select compact.**
`globals.css:184-192` `.form-select-compact` đặt `padding-right: 0.5rem`,
ghi đè `pr-10` của `.form-select`, trong khi mũi tên SVG vẫn ở
`right 12px center` + `16px` → mũi tên đè lên chữ ("Tất cả" bị cắt).

**Chưa đồng bộ kiểu hiển thị select**: 20+ `<select>` native dùng class tay
(`app/impact-match/page.tsx:391`, `app/opportunities/radar/page.tsx:275`,
`app/resource-exchange/page.tsx:553,593`, `app/admin/data-quality/page.tsx:176`,
`app/teacher/page.tsx:712,833,846`, `app/sponsor/page.tsx:584,900,914`,
`app/school/page.tsx`, `app/admin/users/page.tsx:156,196,210`,
`components/map/tools/*`) → mũi tên mặc định của trình duyệt, khác với
`form-select` ở map/impact-match → "dropbox chưa đồng bộ".

### 3. `/api/map/pois` 502

Đo trực tiếp: backend `200` trong 0.7–1.3 s với đúng bbox trong log
(375 867 bytes); qua Vercel BFF cũng `200`. Vậy 502 trong log là **cửa sổ swap
image của Render** (cold start), không phải lỗi thường trực.

Nhưng BFF có 2 lỗi thật (`app/api/map/pois/route.ts`):
- `:27-28` nếu backend OK nhưng `items.length === 0` thì rơi xuống `:34` trả
  **502** — nói dối: backend khoẻ, vùng không có POI.
- `:21` không `cache: 'no-store'`; lỗi mạng chỉ thử 1 lần → cold start 1 lần
  là toast lỗi ngay.

### 4. `/offline-tutor` header chưa đồng bộ

`app/offline-tutor/page.tsx:213-238` tự dựng khung: `flex h-dvh flex-col`, header
`px-4 py-3` lồng `px-4 sm:px-6 lg:px-8 xl:px-10` (padding đôi), body
`:240-241` cũng lặp `px-4` hai lớp → lề lệch so với `ContentShell`
(`px-4 sm:px-6 lg:px-8 xl:px-10 py-6 sm:py-8`). Không dùng khung chung.

### 5. "Còn chú thích thừa" — head khối hero còn sót

`b8aaffd` đã xoá `SectionHeader`, nhưng các trang tự dựng khối head riêng vẫn
còn (eyebrow pill + h1 + đoạn mô tả dài), không đồng bộ với các trang đã gọn:
- `app/language-bridge/page.tsx:237-250` (eyebrow + h1 3xl + p dài)
- `app/impact/page.tsx:201-213` (eyebrow "Impact Analytics AI" + h1 + p 3 dòng)
- `app/resource-exchange/page.tsx:405-410` (eyebrow pill "Cặp ghép #N" — hợp lệ,
  nhưng pill ở đầu trang cần kiểm)
- `app/community/page.tsx:217-226` (eyebrow "EduMap Community" + h1 + p)

### 6. Rò chữ tiếng Anh ra người dùng

- `app/opportunities/radar/page.tsx:263` in thẳng `result.reason` từ backend:
  `AI unavailable -- template fallback (No LLM provider)` — đúng chuỗi chủ repo
  dán. Cần dịch/nuốt, không in raw.
- `app/career/predictive/page.tsx:95,98,120` — "Profile Verified", "Data Driven",
  "Match Score"; `:39` — "High Fit"/"Learning"/"Skill Gap" (tiếng Anh).
- `app/opportunities/radar/page.tsx:274,307,312,314` — typo "cơ hộp" (4 chỗ).

## Phases

### Phase 1 — Hydration (sửa 1 chỗ là hết #418/#423 toàn site)
1. `AuthContext.tsx`: `useState(null)` thay vì `authService.getUser()`.
2. `BottomNav.tsx`: khi `authLoading` → NAV_ITEMS mặc định (server và client
   lần đầu vẽ giống nhau).
3. `HubTabBar.tsx`: khi `authLoading` → không lọc theo role.
4. 8 trang đọc auth trong render → chuyển sang `useAuth()` (user/loading).
   Riêng `scholarships/[id]:287`, `career/page.tsx:61` chỉ cần đổi sang `user`.

### Phase 2 — Form control
5. `globals.css`: `.form-select-compact` giữ `padding-right: 1.75rem` + arrow
   12px/background-size 14px; thêm `.form-date` (không `appearance-none`,
   `color-scheme` theo theme để lịch native hiện đúng ở dark mode).
6. `ClimateGuardianTool.tsx:157`: `form-select` → `form-date`.
7. Các `<select>` filter native → `form-select form-select-compact` (đồng bộ).

### Phase 3 — Header/frame đồng bộ
8. `offline-tutor`: dùng `ContentShell`-style (`px-4 sm:px-6 lg:px-8 xl:px-10`),
   bỏ padding đôi, header gọn (h1 + 1 dòng phụ).
9. `language-bridge`: bỏ eyebrow pill + đoạn mô tả dài → h1 + 1 dòng phụ.
10. `impact`: bỏ eyebrow pill + rút mô tả còn 1 dòng.
11. `community`: bỏ eyebrow pill, giữ h1 + dòng lọc.

### Phase 4 — Copy
12. `radar`: không in raw `reason`; map sang câu tiếng Việt; "cơ hộp" → "cơ hội".
13. `career/predictive`: 4 nhãn tiếng Anh → tiếng Việt.

### Phase 5 — BFF pois
14. `app/api/map/pois/route.ts`: backend OK + 0 item → 200 `{data: []}`;
    thêm `cache: 'no-store'` + retry 2 lần; 502 chỉ khi thật sự lỗi.

### Phase 6 — Verify
15. `tsc --noEmit` (đếm lỗi phải bằng baseline 413), balance scan, grep gate,
    commit + push, theo dõi CI, verify host.
