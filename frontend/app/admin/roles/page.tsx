"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useEffect, useState } from "react";
import Link from "next/link";
import { Shield, Plus, Info } from "lucide-react";
import { adminService } from "../../../src/services/admin.service";
export default function AdminRolesPage() {
    const [roles, setRoles] = useState<any[]>([]);
    const [loading, setLoading] = useState(true);
    useEffect(() => {
        async function fetchRoles() {
            try {
                const data = await adminService.getRoles();
                setRoles(data ?? []);
            }
            catch (e) {
                console.error(e);
            }
            finally {
                setLoading(false);
            }
        }
        fetchRoles();
    }, []);
    if (loading)
        return <div className="p-8 text-center">Đang tải…</div>;
    return (<div className="max-w-4xl mx-auto p-8">
      <div className="flex justify-between items-center mb-6">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Shield className="w-6 h-6 text-primary"/>
          Quản trị – Vai trò
        </h1>
        <Link href="/admin/users" className="inline-flex items-center gap-2 rounded-xl bg-primary px-4 py-2 font-bold text-primary-foreground transition-colors hover:bg-primary/85">
          <Plus className="w-4 h-4"/> Gán vai trò cho người dùng
        </Link>
      </div>
      <div className="mb-6 flex items-start gap-3 rounded-xl border border-info/30 bg-info/10 p-4">
        <Info className="mt-0.5 h-4 w-4 shrink-0 text-info"/>
        <p className="text-xs leading-relaxed text-foreground/80">
          Vai trò được gán trong <Link href="/admin/users" className="font-semibold text-primary hover:underline">Người dùng</Link>{" "}
          (mỗi tài khoản đúng một vai trò). Danh sách dưới đây là danh mục tham chiếu — thêm/sửa/xoá
          tại đây không thay đổi quyền của ai cho tới khi được nối với bảng phân quyền.
        </p>
      </div>
      {roles.length === 0 ? (<p>Chưa có vai trò nào.</p>) : (<div className="grid gap-4">
          {roles.map((r: any) => (<div key={r.id} className="p-4 border rounded-lg bg-card flex justify-between items-center">
              <div>
                <h3 className="font-bold text-lg">{r.name}</h3>
                <p className="text-sm text-muted-foreground/60">{r.description || 'Không có mô tả'}</p>
                <span className="text-xs bg-secondary text-foreground/70 px-2 py-1 rounded-full mt-1 inline-block">
                  Cấp độ: {r.level}
                </span>
              </div>
            </div>))}
        </div>)}
    </div>);
}
