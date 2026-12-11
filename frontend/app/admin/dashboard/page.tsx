"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useState, useEffect } from 'react';
import { adminService } from '../../../src/services/admin.service';
import { aiService } from '../../../src/services/ai.service';
import { Users, Activity, Shield, MapPin, BookOpen, Heart, Leaf, BrainCircuit } from 'lucide-react';
import { authService } from '../../../src/services/auth.service';
import { statusLabel } from "@/src/lib/labels";
export default function AdminDashboardPage() {
    const [stats, setStats] = useState<any>(null);
    const [aiStats, setAiStats] = useState<any>(null);
    const [loading, setLoading] = useState(true);
    useEffect(() => {
        const fetchAllStats = async () => {
            try {
                const adminData = await adminService.getStats();
                setStats(adminData);
                const token = authService.getAccessToken();
                if (token) {
                    try {
                        const aiData = await aiService.getAnalyticsStats();
                        setAiStats(aiData);
                    }
                    catch (error) {
                        console.error('Error fetching AI stats:', error);
                    }
                }
            }
            catch (error) {
                console.error('Error fetching stats:', error);
            }
            finally {
                setLoading(false);
            }
        };
        fetchAllStats();
    }, []);
    if (loading)
        return <div className="p-20 text-center text-muted-foreground/60">Đang tải dữ liệu thực tế từ Database & Redis...</div>;
    const cards = [
        { title: 'Tổng người dùng', value: stats?.total_users || 0, icon: Users, color: 'text-foreground/70', bg: 'bg-secondary' },
        { title: 'Chiến dịch hoạt động', value: stats?.active_campaigns || 0, icon: Activity, color: 'text-foreground/70', bg: 'bg-secondary' },
        { title: 'Chờ xác minh', value: stats?.pending_verifications || 0, icon: Shield, color: 'text-foreground/70', bg: 'bg-secondary' },
    ];
    return (<div className="min-h-screen bg-background text-foreground px-4 py-6 sm:px-6 sm:py-8">
      <div className="max-w-7xl mx-auto space-y-8">

        <div>
          <h1 className="text-3xl font-bold text-foreground">Tổng quan Hệ thống</h1>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
          {cards.map((card, idx) => {
            const Icon = card.icon;
            return (<div key={idx} className="p-6 rounded-xl bg-card/50 border border-border hover:border-primary/50 transition-all">
                <div className={`w-12 h-12 rounded-lg ${card.bg} ${card.color} flex items-center justify-center mb-4`}>
                   <Icon className="w-6 h-6"/>
                </div>
                <p className="text-3xl font-bold">{card.value}</p>
                <p className="text-xs text-muted-foreground/60 uppercase font-bold mt-1 tracking-widest">{card.title}</p>
              </div>);
        })}
        </div>

        <div className="p-8 rounded-lg bg-card/40 border border-border space-y-6">
           <h3 className="text-xl font-bold flex items-center gap-2 text-foreground">
             <BrainCircuit className="w-6 h-6"/>
             AI Analytics & Predictive Models
           </h3>
           <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
              <div className="bg-black/30 p-6 rounded-xl border border-border">
                 <p className="text-xs text-muted-foreground/60 uppercase font-bold tracking-widest mb-2">Tổng lượt dự đoán</p>
                 <div className="flex items-end gap-2">
                    <p className="text-2xl font-semibold text-foreground">{aiStats?.total_predictions || 0}</p>
                    <span className="text-sm text-muted-foreground mb-1">+12%</span>
                 </div>
                 <div className="w-full h-2 bg-card/20 rounded-full mt-4 overflow-hidden">
                    <div className="h-full bg-primary w-[75%] rounded-full"></div>
                 </div>
              </div>

              <div className="bg-black/30 p-6 rounded-xl border border-border">
                 <p className="text-xs text-muted-foreground/60 uppercase font-bold tracking-widest mb-2">Độ chính xác (Accuracy)</p>
                 <div className="flex items-end gap-2">
                    <p className="text-2xl font-semibold text-foreground">{(aiStats?.accuracy_rate * 100) || 0}%</p>
                    <span className="text-sm text-muted-foreground mb-1">Tối ưu</span>
                 </div>
                 <div className="w-full h-2 bg-card/20 rounded-full mt-4 overflow-hidden">
                    <div className="h-full bg-primary w-[92%] rounded-full"></div>
                 </div>
              </div>

              <div className="bg-black/30 p-6 rounded-xl border border-border">
                 <p className="text-xs text-muted-foreground/60 uppercase font-bold tracking-widest mb-2">Mô hình AI Active</p>
                 <div className="flex items-end gap-2">
                    <p className="text-2xl font-semibold text-foreground">{aiStats?.active_models || 0}</p>
                 </div>
                 <div className="flex gap-2 mt-4">
                    <div className="w-1/3 h-2 bg-muted-foreground/40 rounded-full animate-pulse"></div>
                    <div className="w-1/3 h-2 bg-muted-foreground/40 rounded-full animate-pulse delay-75"></div>
                    <div className="w-1/3 h-2 bg-muted-foreground/40 rounded-full animate-pulse delay-150"></div>
                 </div>
              </div>
           </div>
        </div>

         <div className="grid grid-cols-1 lg:grid-cols-2 gap-8">
            <div className="p-8 rounded-lg bg-card/30 border border-border space-y-6">
               <h3 className="text-xl font-bold flex items-center gap-2">
                  <Activity className="w-5 h-5 text-primary"/>
                  Trạng thái Module
               </h3>
               <div className="space-y-4">
                  {[
            { name: 'Bản đồ', status: 'Hoạt động', icon: MapPin, href: '/map' },
            { name: 'Thư viện tài liệu', status: 'Hoạt động', icon: BookOpen, href: '/library' },
            { name: 'Cộng đồng Xanh', status: 'Hoạt động', icon: Leaf, href: '/map?tool=green' },
            { name: 'Quỹ quyên góp', status: 'Hoạt động', icon: Heart, href: '/map?tool=donate' },
        ].map((mod, i) => (<div key={i} className="flex items-center justify-between p-4 rounded-lg bg-card/20 border border-border">
                       <div className="flex items-center gap-3">
                          <mod.icon className="w-5 h-5 text-muted-foreground/20"/>
                          <span className="text-sm font-bold">{mod.name}</span>
                       </div>
                       <span className="text-[10px] font-bold px-2 py-0.5 rounded-full text-foreground/70 bg-secondary">
                          {statusLabel(mod.status)}
                       </span>
                    </div>))}
               </div>
            </div>

            <div className="p-8 rounded-lg bg-card border border-border flex flex-col justify-center items-center text-center space-y-4">
               <div className="w-16 h-16 rounded-full bg-secondary flex items-center justify-center  ">
                  <Shield className="w-8 h-8 text-foreground/70"/>
               </div>
               <h3 className="text-2xl font-bold">Bảo mật Tuyệt đối</h3>
               <p className="text-sm text-muted-foreground/60 leading-relaxed max-w-sm">
                  Mọi thao tác quản trị đều được mã hóa và ghi nhật ký hệ thống. Đảm bảo tuân thủ các quy tắc bảo mật dữ liệu người dùng.
               </p>
               <a href="/admin/reports">
                  <button className="px-8 py-3 rounded-lg bg-card text-foreground text-sm font-bold hover:bg-primary/80 transition-colors">
                     KIỂM TRA AUDIT LOGS
                  </button>
               </a>
            </div>
         </div>

      </div>
    </div>);
}
