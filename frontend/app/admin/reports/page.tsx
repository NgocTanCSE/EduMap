"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect } from 'react';
import { adminService } from '../../../src/services/admin.service';
import { FileText, Calendar, User, Activity, ChevronLeft, ChevronRight, Clock, Database } from 'lucide-react';
export default function AdminAuditLogsPage() {
    const [logs, setLogs] = useState<any[]>([]);
    const [meta, setMeta] = useState({ total: 0, page: 1, limit: 10, totalPages: 1 });
    const [loading, setLoading] = useState(true);
    const fetchLogs = async (page = 1) => {
        setLoading(true);
        try {
            const response = await adminService.getAuditLogs({ page, limit: 10 });
            setLogs(response.items);
            setMeta(response.meta);
        }
        catch (error) {
            console.error('Error fetching audit logs:', error);
        }
        finally {
            setLoading(false);
        }
    };
    useEffect(() => {
        fetchLogs(meta.page);
    }, [meta.page]);
    return (<div className="min-h-screen bg-background text-foreground px-4 py-6 sm:px-6 sm:py-8">
      <div className="max-w-7xl mx-auto space-y-8">

        <div className="flex flex-wrap gap-3 justify-between items-end">
          <div>
            <h1 className="text-xl sm:text-3xl font-bold flex items-center gap-3 text-foreground">
              <Activity className="w-6 h-6 sm:w-8 sm:h-8 shrink-0"/>
              Nhật ký Hoạt động
            </h1>
            <p className="text-muted-foreground/60 text-sm mt-1">Theo dõi các thay đổi quan trọng trong hệ thống.</p>
          </div>
        </div>

        <div className="rounded-xl overflow-hidden border border-border bg-card/30">
          {loading ? (<div className="p-20 text-center text-muted-foreground/60">Đang tải dữ liệu...</div>) : (<>
              <div className="overflow-x-auto">
              <table className="w-full min-w-[640px] text-left border-collapse">
                <thead>
                  <tr className="bg-card/50">
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Thời gian</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Người thực hiện</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Hành động</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Tài nguyên</th>
                    <th className="p-3 sm:p-6 text-xs font-bold text-muted-foreground/60 uppercase">Chi tiết</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/5">
                  {logs.map(log => (<tr key={log.id} className="hover:bg-card/20 transition-colors text-sm">
                      <td className="p-3 sm:p-6">
                        <div className="flex items-center gap-2 text-muted-foreground/60">
                          <Clock className="w-3.5 h-3.5"/>
                          {new Date(log.created_at).toLocaleString('vi-VN')}
                        </div>
                      </td>
                      <td className="p-3 sm:p-6">
                        <div className="flex items-center gap-3">
                           <div className="w-8 h-8 rounded-lg bg-card flex items-center justify-center text-[10px] font-bold">
                              {log.user?.full_name?.charAt(0) || 'U'}
                           </div>
                           <div>
                              <p className="font-bold">{log.user?.full_name || 'Hệ thống'}</p>
                              <p className="text-[10px] text-muted-foreground/45">{log.user?.email || ''}</p>
                           </div>
                        </div>
                      </td>
                      <td className="p-3 sm:p-6">
                        <span className="px-2 py-1 rounded bg-secondary text-foreground/70 text-[10px] font-bold border border-border">
                          {log.action}
                        </span>
                      </td>
                      <td className="p-3 sm:p-6">
                        <div className="flex items-center gap-2">
                           <Database className="w-3.5 h-3.5 text-muted-foreground/20"/>
                           <span className="text-muted-foreground/60 uppercase text-[10px] font-bold">{log.resource}</span>
                        </div>
                      </td>
                      <td className="p-3 sm:p-6 max-w-xs overflow-hidden text-ellipsis whitespace-nowrap text-muted-foreground/60 italic">
                        {JSON.stringify(log.new_data)}
                      </td>
                    </tr>))}
                </tbody>
              </table>
              </div>

              <div className="p-4 sm:p-6 border-t border-border flex flex-wrap gap-3 justify-between items-center">
                <p className="text-xs text-muted-foreground/60">
                  Hiển thị {logs.length} trên {meta.total} bản ghi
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
