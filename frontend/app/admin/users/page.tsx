"use client";
import React, { useState, useEffect } from 'react';
import { adminService, User } from '../../../src/services/admin.service';
import { toast } from "@/src/lib/toast";
import { Users, Search, CheckCircle, XCircle, ChevronLeft, ChevronRight, Filter, Save } from 'lucide-react';

/** Vai trò khớp `user_role_enum` (xem AGENTS.md §37 — 12 giá trị). */
const ROLE_OPTIONS: { value: string; label: string }[] = [
    { value: "student", label: "Học sinh" },
    { value: "teacher", label: "Giáo viên" },
    { value: "mentor", label: "Mentor" },
    { value: "volunteer", label: "Tình nguyện viên" },
    { value: "sponsor", label: "Nhà tài trợ" },
    { value: "school_rep", label: "Đại diện trường" },
    { value: "university_rep", label: "Đại diện đại học" },
    { value: "business_partner", label: "Doanh nghiệp" },
    { value: "school", label: "Nhà trường" },
    { value: "moderator", label: "Kiểm duyệt viên" },
    { value: "admin", label: "Quản trị viên" },
    { value: "guest", label: "Khách" },
];

const ROLE_LABELS: Record<string, string> = Object.fromEntries(
    ROLE_OPTIONS.map((r) => [r.value, r.label]),
);

const STATUS_OPTIONS: { value: string; label: string }[] = [
    { value: "active", label: "Đang hoạt động" },
    { value: "pending", label: "Chờ xác minh" },
    { value: "inactive", label: "Ngưng hoạt động" },
    { value: "banned", label: "Bị chặn" },
];

export default function AdminUsersPage() {
    const [users, setUsers] = useState<User[]>([]);
    const [meta, setMeta] = useState({ total: 0, page: 1, limit: 10, totalPages: 1 });
    const [loading, setLoading] = useState(true);
    const [searchTerm, setSearchTerm] = useState('');
    const [statusFilter, setStatusFilter] = useState('');
    /** Bản nháp chỉnh sửa theo từng user: role/status chưa lưu. */
    const [drafts, setDrafts] = useState<Record<string, { role: string; status: string }>>({});
    const [savingId, setSavingId] = useState<string | null>(null);
    /** Vai trò thực tế trong `user_role_enum` (production có thể chỉ còn 6 giá trị). */
    const [enumRoles, setEnumRoles] = useState<string[]>([]);
    const roleOptions = enumRoles.length > 0
        ? enumRoles.map((value) => ({ value, label: ROLE_LABELS[value] || value }))
        : ROLE_OPTIONS;
    useEffect(() => {
        void adminService.getUserRoles().then(setEnumRoles);
    }, []);
    const fetchUsers = async (page = 1) => {
        setLoading(true);
        try {
            const response = await adminService.getUsers({
                page,
                limit: 10,
                search: searchTerm,
                status: statusFilter
            });
            setUsers(response.items);
            setMeta(response.meta);
            setDrafts({});
        }
        catch (error) {
            console.error('Error fetching users:', error);
            toast.error('Không tải được danh sách người dùng.');
        }
        finally {
            setLoading(false);
        }
    };
    useEffect(() => {
        fetchUsers(meta.page);
    }, [meta.page, statusFilter]);
    const handleSearch = (e: React.FormEvent) => {
        e.preventDefault();
        fetchUsers(1);
    };
    const handleUpdateStatus = async (userId: string, status: string) => {
        if (!confirm(`Bạn có chắc chắn muốn thay đổi trạng thái người dùng sang ${status}?`))
            return;
        try {
            await adminService.updateUserStatus(userId, status);
            toast.success('Đã cập nhật trạng thái người dùng.');
            fetchUsers(meta.page);
        }
        catch (error) {
            toast.error(error instanceof Error ? error.message : 'Cập nhật trạng thái thất bại');
        }
    };
    const draftFor = (u: User) => drafts[u.id] ?? { role: u.role, status: u.status };
    const setDraft = (u: User, patch: Partial<{ role: string; status: string }>) => {
        setDrafts(prev => ({ ...prev, [u.id]: { ...draftFor(u), ...patch } }));
    };
    const isDirty = (u: User) => {
        const d = drafts[u.id];
        return !!d && (d.role !== u.role || d.status !== u.status);
    };
    const handleSaveUser = async (u: User) => {
        const d = draftFor(u);
        const roleChanged = d.role !== u.role;
        const statusChanged = d.status !== u.status;
        if (!roleChanged && !statusChanged) {
            toast.info('Không có thay đổi nào để lưu.');
            return;
        }
        // Đổi vai trò là hành động nhạy cảm — luôn confirm.
        if (roleChanged) {
            const roleLabel = roleOptions.find(r => r.value === d.role)?.label || d.role;
            if (!window.confirm(`Đổi vai trò của ${u.email} thành “${roleLabel}”? Hành động này thay đổi quyền truy cập ngay lập tức.`))
                return;
        }
        if (statusChanged && d.status === 'banned' && !window.confirm(`Chặn ${u.email}? Người dùng sẽ không thể đăng nhập.`))
            return;
        setSavingId(u.id);
        try {
            await adminService.updateUser(u.id, {
                ...(roleChanged ? { role: d.role } : {}),
                ...(statusChanged ? { status: d.status } : {}),
            });
            toast.success('Đã cập nhật người dùng.');
            await fetchUsers(meta.page);
        }
        catch (error) {
            toast.error(error instanceof Error ? error.message : 'Cập nhật người dùng thất bại');
        }
        finally {
            setSavingId(null);
        }
    };
    return (<div className="min-h-screen bg-background text-foreground px-4 py-6 sm:px-6 sm:py-8">
      <div className="max-w-7xl mx-auto space-y-8">

        <div className="flex flex-wrap gap-3 justify-between items-end">
          <div>
            <h1 className="text-xl sm:text-3xl font-bold flex items-center gap-3 text-foreground">
              <Users className="w-6 h-6 sm:w-8 sm:h-8 shrink-0"/>
              Quản lý Người dùng
            </h1>
            <p className="text-muted-foreground/60 text-sm mt-1">Quản trị toàn bộ tài khoản người dùng trong hệ thống.</p>
          </div>
          <div className="flex gap-4">
             <div className="p-4 rounded-lg bg-card border border-border text-center">
                <p className="text-xl font-bold">{meta.total}</p>
                <p className="text-[10px] text-muted-foreground/60 uppercase font-bold">Tổng người dùng</p>
             </div>
          </div>
        </div>

        <div className="flex flex-wrap gap-4 items-center p-4 rounded-xl bg-card/50 border border-border">
          <form onSubmit={handleSearch} className="flex-1 w-full sm:w-auto min-w-0 sm:min-w-[300px] relative">
            <Search className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground/45"/>
            <input type="text" placeholder="Tìm kiếm theo tên hoặc email..." className="w-full bg-card border border-border rounded-lg py-3 pl-12 pr-4 text-base sm:text-sm outline-none focus:border-primary transition-colors" value={searchTerm} onChange={(e) => setSearchTerm(e.target.value)}/>
          </form>

          <div className="flex items-center gap-2 bg-card border border-border rounded-lg px-4 py-2">
            <Filter className="w-4 h-4 text-muted-foreground/45"/>
            <select className="bg-transparent text-base sm:text-sm outline-none" value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)}>
              <option value="">Tất cả trạng thái</option>
              <option value="active">Đang hoạt động</option>
              <option value="banned">Bị chặn</option>
              <option value="pending">Chờ xác minh</option>
            </select>
          </div>

          <button onClick={() => fetchUsers(1)} className="px-6 py-3 rounded-lg bg-primary hover:bg-primary/80 text-sm font-bold transition-all">
            Tìm kiếm
          </button>
        </div>

        <div className="rounded-xl overflow-hidden border border-border bg-card/30">
          {loading ? (<div className="p-20 text-center text-muted-foreground/60">Đang tải dữ liệu...</div>) : (<>
              <div className="overflow-x-auto">
              <table className="w-full min-w-[760px] text-left border-collapse">
                <thead>
                  <tr className="bg-card/50">
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Người dùng</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Vai trò</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Trạng thái</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Ngày gia nhập</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase text-right">Thao tác</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/5">
                  {users.map(user => (<tr key={user.id} className="hover:bg-card/20 transition-colors">
                      <td className="p-3 sm:p-6">
                        <div className="flex items-center gap-4">
                          <div className="w-10 h-10 rounded-xl bg-secondary flex items-center justify-center text-sm font-bold border border-border">
                            {user.full_name?.charAt(0) || user.email.charAt(0)}
                          </div>
                          <div>
                            <p className="text-sm font-bold">{user.full_name || 'N/A'}</p>
                            <p className="text-[10px] text-muted-foreground/60">{user.email}</p>
                          </div>
                        </div>
                      </td>
                      <td className="p-3 sm:p-6">
                        <select
                          value={draftFor(user).role}
                          disabled={savingId === user.id}
                          onChange={(e) => setDraft(user, { role: e.target.value })}
                          aria-label={`Vai trò của ${user.email}`}
                          className="h-9 min-w-[9rem] rounded-lg border border-border bg-background px-2 text-xs outline-none focus:border-primary disabled:opacity-50"
                        >
                          {!roleOptions.some((r) => r.value === draftFor(user).role) && (
                            <option value={draftFor(user).role}>{draftFor(user).role || "—"}</option>
                          )}
                          {roleOptions.map((r) => (<option key={r.value} value={r.value}>{r.label}</option>))}
                        </select>
                      </td>
                      <td className="p-3 sm:p-6">
                        <select
                          value={draftFor(user).status}
                          disabled={savingId === user.id}
                          onChange={(e) => setDraft(user, { status: e.target.value })}
                          aria-label={`Trạng thái của ${user.email}`}
                          className={`h-9 min-w-[8.5rem] rounded-lg border px-2 text-xs font-bold outline-none focus:border-primary disabled:opacity-50 ${
                            draftFor(user).status === 'active'
                              ? 'border-success/40 bg-success/10 text-success'
                              : draftFor(user).status === 'pending'
                                ? 'border-warning/40 bg-warning/10 text-warning'
                                : 'border-destructive/40 bg-destructive/10 text-destructive'
                          }`}
                        >
                          {!STATUS_OPTIONS.some((s) => s.value === draftFor(user).status) && (
                            <option value={draftFor(user).status}>{draftFor(user).status || "—"}</option>
                          )}
                          {STATUS_OPTIONS.map((s) => (<option key={s.value} value={s.value}>{s.label}</option>))}
                        </select>
                      </td>
                      <td className="p-3 sm:p-6 text-xs text-muted-foreground/60">
                        {new Date(user.created_at).toLocaleDateString('vi-VN')}
                      </td>
                      <td className="p-3 sm:p-6 text-right">
                        <div className="flex justify-end gap-2">
                          <button
                            type="button"
                            onClick={() => handleSaveUser(user)}
                            disabled={savingId === user.id || !isDirty(user)}
                            aria-label={`Lưu thay đổi cho ${user.email}`}
                            title="Lưu thay đổi vai trò / trạng thái"
                            className="inline-flex items-center gap-1 rounded-lg bg-primary/10 hover:bg-primary/20 px-2.5 py-2 text-[11px] font-bold text-primary transition-colors disabled:opacity-30"
                          >
                            <Save className="w-4 h-4"/> Lưu
                          </button>
                          {user.status === 'active' ? (<button type="button" onClick={() => handleUpdateStatus(user.id, 'banned')} aria-label={`Chặn ${user.email}`} title="Chặn người dùng" className="p-2 rounded-lg bg-destructive/10 hover:bg-destructive/20 text-destructive transition-colors">
                              <XCircle className="w-4 h-4"/>
                            </button>) : (<button type="button" onClick={() => handleUpdateStatus(user.id, 'active')} aria-label={`Bỏ chặn ${user.email}`} title="Bỏ chặn" className="p-2 rounded-lg bg-success/10 hover:bg-success/20 text-success transition-colors">
                              <CheckCircle className="w-4 h-4"/>
                            </button>)}
                        </div>
                      </td>
                    </tr>))}
                </tbody>
              </table>
              </div>

              
              <div className="p-4 sm:p-6 border-t border-border flex flex-wrap gap-3 justify-between items-center">
                <p className="text-xs text-muted-foreground/60">
                  Hiển thị {users.length} trên {meta.total} người dùng
                </p>
                <div className="flex gap-2">
                  <button disabled={meta.page <= 1} onClick={() => setMeta({ ...meta, page: meta.page - 1 })} className="p-2 rounded-xl bg-card border border-border disabled:opacity-30">
                    <ChevronLeft className="w-5 h-5"/>
                  </button>
                  <button disabled={meta.page >= meta.totalPages} onClick={() => setMeta({ ...meta, page: meta.page + 1 })} className="p-2 rounded-xl bg-card border border-border disabled:opacity-30">
                    <ChevronRight className="w-5 h-5"/>
                  </button>
                </div>
              </div>
            </>)}
        </div>

      </div>
    </div>);
}
