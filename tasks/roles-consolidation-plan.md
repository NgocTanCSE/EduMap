# Kế hoạch gộp role — EduMap (2026-12-03)

Nguồn: khảo sát code + chuẩn ngành (Bộ Giáo dục NZ, Skoolia, openSIS, Schoolyi,
aivroo, NIST SP 800-162 "role explosion", Amplitude/Retrench RBAC guides).

## 1. Hiện trạng (đo được)

### 1.1 Ba định nghĩa role KHÔNG khớp nhau

| Nguồn | Số role | Danh sách |
|---|---|---|
| `schema.sql` `user_role_enum` (production dùng) | **12** | super_admin, admin, moderator, school_rep, university_rep, business_partner, sponsor, teacher, mentor, volunteer, student, guest |
| `frontend/src/types/auth-types.ts` `UserRole` | **15** | 12 trên + **parent, donor, employer, community_coord, support_staff, partner** − business_partner |
| bảng `roles` (seed.sql, id 1..12) | **12** | Super Admin, Admin, Moderator, School, University, Business, Sponsor, Teacher, Mentor, Volunteer, Student, Guest |

→ FE `UserRole.PARENT/DONOR/EMPLOYER/PARTNER/COMMUNITY_COORD/SUPPORT_STAFF` gửi lên
register sẽ bị DB enum **từ chối** (hoặc tạo student vì register giờ bỏ role).
FE `UserRole.BUSINESS_PARTNER` **không tồn tại** nhưng DB có.

### 1.2 Chỉ 3 role thực sự được dùng trong logic

| Role group | Dùng ở đâu | Số chỗ |
|---|---|---|
| `admin` / `moderator` / `super_admin` | 12 helper `ensure_admin`/`require_admin_db` ở 11 module | mọi gate ghi/admin |
| `student` | register mặc định + seed 22 user | — |
| `sponsor` / `donor` | seed + impact-match sponsor profile | 4 |

**7 role còn lại (school_rep, university_rep, business_partner, teacher, mentor,
volunteer, guest, partner…) KHÔNG có bất kỳ nhánh `if role == ...` nào** — chỉ là
nhãn hiển thị trong dashboard/seed. Kiểm chứng:
`grep -rn 'role.*"<name>"' backend/src` → 0 hit ngoài admin/staff.

### 1.3 Hệ quả

- 8–15 role nhưng 0 quyền khác nhau → người dùng thấy "role" như trang trí.
- Register bỏ role (fix P0 trước) → FE login vẫn cho chọn 7 role, nhưng luôn tạo `student`
  → **UI nói dối người dùng**.
- 3 danh sách lệch → `admin/roles` page hiển thị bảng `roles` (Super Admin…) nhưng
  gate thật đọc enum (`admin`) → sửa bảng roles không đổi quyền gì (đúng như
  Schoolyi cảnh báo: "no editable permission matrix").

## 2. Chuẩn ngành (rút từ nguồn đã tra)

1. **5–7 role là mức lành mạnh** (Amplitude: "most organizations succeed with 5–7";
   Retool; NIST: "if nobody can list them from memory, too many").
2. **NIST SP 800-162 §2.1** gọi hiện tượng này là *role explosion*; dấu hiệu gộp:
   role chỉ khác nhau 1 quyền, hoặc role mô tả *tình huống* thay vì *công việc*.
3. **Nhóm theo chức năng công việc**, không theo org chart (openSIS/Skoolia:
   Super Admin, School Admin, Teacher, Student, Parent, Support/Finance, Vendor).
4. **Không dùng role để mô tả phạm vi dữ liệu** — phạm vi (trường nào, lớp nào)
   là scope/attribute, không phải role mới (Forest RBAC, Amplitude).
5. **Không có ma trận quyền sửa được nếu code không đọc nó** (Schoolyi) — hoặc
   xoá bảng `roles` editable, hoặc làm cho nó thực sự có hiệu lực. Không để nửa vời.
6. **Mọi user phải có audit trail riêng** — không chia sẻ account (Bộ GD NZ).
7. Admin thật chỉ 2–3 người; "user management admin" tách khỏi "super admin".

## 3. Đề xuất: 6 role

Ánh xạ 12 enum hiện tại → 6, giữ tương thích ngược (migration map dữ liệu cũ).

| # | Role mới | Gộp từ | Quyền thực tế |
|---|---|---|---|
| 1 | `admin` | super_admin, admin, moderator | Toàn quyền admin (stats, users, content, crawl, audit-log, roles). Moderator giữ khả năng duyệt nội dung — nếu cần tách, dùng **scope** "content-only", không tạo role riêng |
| 2 | `school` | school_rep, university_rep, business_partner | Đại diện tổ chức: quản lý điểm/học bổng/sự kiện của org mình (scope = org_id). Là **publisher**, không phải admin |
| 3 | `teacher` | teacher, mentor | Người dạy/tư vấn: tạo nội dung học tập, lịch mentor, trả lời hỏi đáp |
| 4 | `student` | student, guest, volunteer | Người học: dùng bản đồ, học bổng, khóa học, tình nguyện. Guest = student chưa verify email (dùng **status**, không phải role) |
| 5 | `parent` | parent (mới, giữ) | Phụ huynh: xem tiến độ con (scope = child link, chưa có bảng → để dành) |
| 6 | `sponsor` | sponsor, donor | Nhà tài trợ: đăng nhu cầu tài trợ, xem ImpactMatch |

**Bỏ hẳn**: `business_partner` (→ school hoặc sponsor tuỳ ngữ cảnh),
`employer` (→ school), `partner` (→ school), `community_coord` (→ admin scope),
`support_staff` (→ admin scope), `donor` (→ sponsor).

Nếu sau này cần "employer" tách khỏi "school" thì đó là **thuộc tính org_type**,
không phải role mới.

## 4. Task list

### Phase 1 — Chuẩn hoá nguồn sự thật (không đổi hành vi)

- [ ] **Task 1**: Đồng bộ 3 danh sách role về đúng 12 enum production
  - Sửa `frontend/src/types/auth-types.ts`: bỏ PARENT, DONOR, EMPLOYER,
    COMMUNITY_COORD, SUPPORT_STAFF, PARTNER; thêm BUSINESS_PARTNER = 'business_partner'
  - Sửa bảng `roles` seed cho khớp tên enum (name = snake_case như `student`)
  - AC: 3 danh sách có cùng tập giá trị; `tsc --noEmit` sạch; `bash -n`; grep không còn role lạ
  - Files: `frontend/src/types/auth-types.ts`, `backend/src/database/seed.sql`
  - Size: S

- [ ] **Task 2**: Sửa register flow — trả role đúng + nếu muốn cho chọn role thì whitelist an toàn
  - Hiện: `let _role = form.role;` bỏ qua hoàn toàn nhưng API vẫn trả `role: student`
  - Sửa: giữ bỏ role khỏi register (đúng bảo mật P0) **nhưng** xoá chọn role ở FE login
    (ROLES array) để UI không nói dối; hoặc giữ chọn role → luôn tạo `student` + toast
    "Tài khoản mới ở vai trò học sinh; nâng quyền do quản trị viên"
  - AC: FE không còn cho chọn role không tồn tại; register vẫn luôn student
  - Files: `frontend/app/auth/login/page.tsx`, `backend/src/modules/auth.rs` (chỉ message)
  - Size: S

### Checkpoint 1
- [ ] 3 danh sách role khớp nhau (script so sánh)
- [ ] Build FE + cargo check xanh
- [ ] Register/ login không đổi hành vi ngoài role label

### Phase 2 — Migration về 6 role (có thay đổi dữ liệu)

- [ ] **Task 3**: Viết migration SQL map 12 → 6 (idempotent, có backup)
  - `ALTER TYPE user_role_enum` không xoá giá trị được (Postgres) → tạo enum mới
    `user_role_enum_v2`, `ALTER TABLE users ALTER COLUMN role TYPE ... USING (map)`,
    rename lại, DROP enum cũ
  - Map: super_admin/admin/moderator → admin; school_rep/university_rep/
    business_partner/employer/partner → school; teacher/mentor → teacher;
    student/guest/volunteer → student; sponsor/donor → sponsor; parent → parent
  - AC: chạy trên DB staging → đếm user mỗi role khớp tổng; rollback script có sẵn
  - Files: `backend/src/database/migrations/consolidate_user_roles.sql` (mới)
  - Size: M
  - **Rủi ro cao — user phải chạy tay trên Supabase sau khi review**

- [ ] **Task 4**: Thống nhất `ensure_admin` về 1 helper dùng chung
  - Hiện 12 helper trùng ở 11 module, 3 biến thể (có/không super_admin)
  - Sửa: tất cả gọi `crate::common::auth::require_admin_db`; xoá helper local
  - AC: grep `fn ensure_admin` → chỉ còn 1 (common/auth.rs); balance OK
  - Files: `modules/{business,mentor,summer,intl,scholar,notifications,career,gamification,certificate,audit_log,pin}.rs`
  - Size: M

### Checkpoint 2
- [ ] Migration map đúng trên staging
- [ ] Admin gate hoạt động với role mới (test production: admin 200, student 403)
- [ ] Không module nào còn so role "moderator"/"super_admin"

### Phase 3 — Dọn UI role thừa

- [ ] **Task 5**: `/admin/roles` — bỏ ma trận quyền giả (Schoolyi anti-pattern)
  - Hoặc xoá trang + BFF (nếu không ai dùng), hoặc chuyển read-only "Role hệ thống"
    hiển thị 6 role + mô tả, không cho tạo/sửa (vì code không đọc `permissions`)
  - AC: trang không cho tạo role mới giả vờ có quyền; BE `POST /roles` trả 403/404
  - Files: `frontend/app/admin/roles/page.tsx`, `backend/src/modules/role.rs`
  - Size: S

- [ ] **Task 6**: Cập nhật label/seed + AGENTS.md
  - Seed users demo về 6 role; description role tiếng Việt đúng nghĩa
  - AGENTS.md section: 3 nguồn role, 6 role mới, migration, scope-based rule
  - AC: seed idempotent; docs ghi rõ
  - Files: `backend/src/database/seed.sql`, `AGENTS.md`
  - Size: S

### Checkpoint 3 (final)
- [ ] 6 role trên production, mọi user map thành công
- [ ] FE/BE/DB 1 nguồn sự thật; `npx tsc --noEmit` + `cargo test` + deploy xanh

## 5. Rủi ro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Đổi enum Postgres không rollback được dễ | Cao | Backup `pg_dump` trước; script rollback kèm; chạy staging trước |
| User thật đang có role bị map sai (vd employer→school) | Trung | Map theo nghĩa nghiệp vụ; log từng user đổi role; review danh sách trước khi commit |
| `admin` gộp moderator → moderator có quyền xoá user | Trung | Dùng scope "content-only" cho moderator thay vì role riêng — hoặc giữ `moderator` là role thứ 7 nếu không muốn đổi |
| JWT cũ chứa role cũ trong token 7 ngày | Trung | `require_admin_db` đọc lại DB → token cũ không có hại; không cần invalidate |
| FE hardcode role string ở nhiều nơi | Thấp | Task 1 gom về enum |

## 6. Quyết định của chủ repo (2026-12-03) — CHỐT

1. **Giữ `moderator` là role riêng** → không gộp vào admin.
2. **Bỏ role `parent`** → còn **6 role**: admin, moderator, school, teacher, student, sponsor.
3. **`/admin/roles` + bảng roles/permissions/role_permissions: GIỮ NGUYÊN** — chủ repo
   chấp nhận đây là khung template chưa dùng; không xoá, không chuyển read-only
   trong đợt này. Ghi nhận rủi ro "UI nói dối" ở AGENTS.md, xử lý sau.
4. **`super_admin` → gộp vào `admin`** (đúng nghĩa: 1 role quản trị tối cao).

### 6.1 Kiểm chứng bổ sung (phần "admin role")

- `users.role` = `user_role_enum`, **không** FK `roles.id` → 2 hệ độc lập.
- Bảng `permissions`: 10 dòng nhưng `resource` = `resource_0..resource_9` (placeholder).
- Bảng `role_permissions`: **0 dòng**.
- **0 hit** code đọc `permissions`/`role_permissions` trên toàn repo.
- `role.rs` chỉ list/detail/create — không quyết định quyền.
- `frontend/app/auth/register/` là **thư mục rỗng** (không có UI register).
- Trang đăng nhập **bắt buộc chọn 1 trong 7 role** trước khi đăng nhập (cả Google
  lẫn dev-login), và gửi `role` lên API (bị bỏ qua) → UI thực sự nói dối.

## 7. Open questions — đã trả lời

- Giữ moderator riêng ✅ · bỏ parent ✅ · roles page giữ nguyên ✅ · super_admin → admin ✅
- Tách `university`/`employer` khỏi `school`: dùng cột `org_type` sau, **không** role mới.
