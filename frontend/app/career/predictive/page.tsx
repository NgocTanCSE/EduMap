"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect, useState } from 'react';
import { BrainCircuit, Star, Compass, ArrowRight, ShieldCheck, Zap, Activity, Book, Loader2, AlertCircle } from 'lucide-react';
import { careerService } from '../../../src/services/career.service';
import { toast } from "@/src/lib/toast";
import { HubTabBar } from '@/components/hubs/HubTabBar';
import ContentShell from '@/components/ui/ContentShell';
import { useAuth } from '@/src/contexts/AuthContext';
import { statusLabel } from "@/src/lib/labels";
interface CareerPath {
    title: string;
    match_score: number;
    explanation: string;
    missing_skills: string[];
    status?: string;
    color?: string;
}
export default function PredictiveCareerPage() {
    const { isLoggedIn, loading: authLoading } = useAuth();
    const [paths, setPaths] = useState<CareerPath[]>([]);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);

    const toSkillList = (value: unknown): string[] => {
        if (Array.isArray(value))
            return value.filter((s): s is string => typeof s === "string" && s.trim().length > 0);
        if (typeof value === "string" && value.trim()) {
            const raw = value.trim();
            if (raw.startsWith("[")) {
                try {
                    const parsed = JSON.parse(raw);
                    if (Array.isArray(parsed))
                        return parsed.filter((s): s is string => typeof s === "string" && s.trim().length > 0);
                }
                catch {
                    /* chuỗi JSON hỏng — cắt tay bên dưới */
                }
            }
            return raw
                .replace(/^\[|\]$/g, "")
                .split(",")
                .map((s) => s.replace(/"/g, "").replace(/'/g, "").trim())
                .filter(Boolean);
        }
        return [];
    };
    useEffect(() => {
        if (authLoading)
            return;
        fetchAIRecommendations();
    }, [authLoading]);
    const fetchAIRecommendations = async () => {
        try {
            setLoading(true);
            setError(null);
            if (!isLoggedIn) {
                setError("Vui lòng đăng nhập để xem phân tích sự nghiệp từ AI.");
                setLoading(false);
                return;
            }
            const data = await careerService.getCareerSuggestions();
            const suggestions = data?.top_suggestions || [];
            if (Array.isArray(suggestions) && suggestions.length > 0) {
                setPaths(suggestions.map((p: any, idx: number) => ({
                    ...p,
                    missing_skills: toSkillList(p?.missing_skills),
                    match_score: Number(p?.match_score) || 0,
                    status: p.match_score > 80 ? 'Phù hợp cao' : p.match_score > 60 ? 'Cần học thêm' : 'Còn thiếu kỹ năng',
                    color: idx === 0 ? 'text-muted-foreground' : idx === 1 ? 'text-muted-foreground' : 'text-muted-foreground'
                })));
            }
            else {
                setPaths([]);
            }
        }
        catch (err: any) {
            console.error("Failed to fetch AI recommendations:", err);
            setError(err.message || "Không thể kết nối với trí tuệ nhân tạo. Vui lòng thử lại sau.");
            toast.error("Lỗi phân tích AI");
        }
        finally {
            setLoading(false);
        }
    };
    if (loading) {
        return (<div className="min-h-dvh bg-background text-foreground flex flex-col items-center justify-center gap-4">
        <Loader2 className="w-12 h-12 text-muted-foreground animate-spin"/>
        <p className="text-foreground/70 font-bold animate-pulse uppercase tracking-widest text-xs">AI đang đọc hồ sơ của bạn...</p>
      </div>);
    }
    if (error) {
        return (<div className="min-h-dvh bg-background text-foreground flex flex-col items-center justify-center p-8 text-center">
        <div className="bg-destructive/10 border border-destructive/20 p-10 rounded-lg max-w-lg">
          <AlertCircle className="w-16 h-16 text-destructive mx-auto mb-6"/>
          <h2 className="text-2xl font-bold mb-4">Ối! Đã có lỗi xảy ra</h2>
          <p className="text-muted-foreground/60 mb-8">{error}</p>
          {!isLoggedIn ? (<button onClick={() => window.location.href = '/auth/login?redirect=/career/predictive'} className="px-8 py-3 bg-card text-foreground font-bold rounded-lg hover:bg-muted transition-all">
              ĐĂNG NHẬP NGAY
            </button>) : (<button onClick={fetchAIRecommendations} className="px-8 py-3 bg-card font-bold rounded-lg hover:bg-card/50 transition-all">
              THỬ LẠI
            </button>)}
        </div>
      </div>);
    }
    return (<ContentShell>
      <HubTabBar hubId="career" />

      <div className="rounded-[22px] bg-card border border-border/80 p-6 sm:p-8 flex flex-col md:flex-row gap-8 items-center shadow-orvel">
           <div className="relative">
              <div className="w-32 h-32 rounded-full border-4 border-border flex items-center justify-center relative">
                 <div className="absolute inset-0 rounded-full border-4 border-primary border-t-transparent animate-spin-slow"/>
                 <BrainCircuit className="w-12 h-12 text-foreground/70"/>
              </div>
              <div className="absolute -bottom-2 -right-2 bg-secondary border border-border p-2 rounded-xl shadow-lg">
                 <Zap className="w-4 h-4 text-foreground"/>
              </div>
           </div>
           <div className="flex-1 text-center md:text-left">
              <p className="text-sm text-muted-foreground/65 leading-relaxed mb-6">
                 Dựa trên lịch sử học tập, kỹ năng hiện tại và các tương tác của bạn trên hệ thống EduMap, AI đã mô phỏng các kịch bản nghề nghiệp phù hợp nhất.
              </p>
              <div className="flex gap-4 justify-center md:justify-start">
                 <div className="flex items-center gap-2 text-[10px] text-foreground/70 font-bold uppercase tracking-widest bg-secondary px-3 py-1.5 rounded-full border border-border">
                    <ShieldCheck className="w-3 h-3"/> Hồ sơ đã xác thực
                 </div>
                 <div className="flex items-center gap-2 text-[10px] text-foreground/70 font-bold uppercase tracking-widest bg-secondary px-3 py-1.5 rounded-full border border-border">
                    <Activity className="w-3 h-3"/> Dựa trên dữ liệu
                 </div>
              </div>
           </div>
        </div>

        <div className="space-y-6">
           <h2 className="text-xl font-bold px-4">Khả năng thích ứng sự nghiệp</h2>
           <div className="grid grid-cols-1 gap-4">
              {paths.length > 0 ? paths.map(path => (<div key={path.title} className="p-8 rounded-xl bg-card border border-border hover:border-foreground/20 transition-all group flex flex-col md:flex-row items-center justify-between gap-6">
                   <div className="flex items-center gap-6">
                      <div className="w-16 h-16 rounded-lg bg-card border border-border flex items-center justify-center group-hover:bg-secondary transition-colors">
                         <Compass className={`w-8 h-8 ${path.color}`}/>
                      </div>
                      <div>
                         <h3 className="text-xl font-bold">{path.title}</h3>
                         <p className="text-xs text-muted-foreground/60">{statusLabel(path.status)} • {path.explanation}</p>
                      </div>
                   </div>
                   <div className="flex items-center gap-8">
                      <div className="text-right">
                         <p className="text-3xl font-bold">{path.match_score}%</p>
                         <p className="text-[10px] text-muted-foreground/60 uppercase tracking-widest font-bold">Độ phù hợp</p>
                      </div>
                      <div className="w-12 h-12 rounded-full border border-border flex items-center justify-center group-hover:bg-muted/30 group-hover:text-foreground transition-all">
                         <ArrowRight className="w-5 h-5"/>
                      </div>
                   </div>
                </div>)) : (<div className="p-10 text-center border border-dashed border-border rounded-xl">
                   <p className="text-muted-foreground/45">AI chưa có đủ dữ liệu để phân tích. Hãy hoàn thành thêm các khóa học và cập nhật kỹ năng nhé!</p>
                </div>)}
           </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
           <div className="p-8 rounded-xl bg-secondary border border-border">
              <h3 className="text-lg font-bold mb-6 flex items-center gap-2">
                 <Star className="w-5 h-5 text-muted-foreground"/>
                 Kỹ năng ưu tiên
              </h3>
              <ul className="space-y-4">
                 {paths[0]?.missing_skills?.slice(0, 3).map(skill => (<li key={skill} className="flex items-center gap-3 text-sm text-foreground/70">
                      <div className="w-1.5 h-1.5 rounded-full bg-foreground/40"/>
                      {skill}
                   </li>)) || (<li className="text-sm text-muted-foreground/60 italic">Cập nhật kỹ năng để nhận gợi ý</li>)}
              </ul>
              <button onClick={() => window.location.href = '/library'} className="w-full mt-8 py-3 rounded-lg bg-primary hover:bg-primary/80 text-primary-foreground text-xs font-bold transition-all">
                 KHÁM PHÁ HỌC LIỆU
              </button>
           </div>
           <div className="p-8 rounded-xl bg-secondary border border-border">
              <h3 className="text-lg font-bold mb-6 flex items-center gap-2">
                 <Book className="w-5 h-5 text-muted-foreground"/>
                 Tài liệu gợi ý từ AI
              </h3>
              <div className="space-y-4">
                 <div className="p-4 rounded-xl bg-black/20 border border-border hover:bg-card/40 cursor-pointer transition-all">
                    <p className="text-xs font-bold">Lộ trình học tập cá nhân hóa</p>
                    <p className="text-[10px] text-muted-foreground/60 mt-1">Dựa trên kịch bản {paths[0]?.title || 'nghề nghiệp'}</p>
                 </div>
              </div>
           </div>
      </div>
    </ContentShell>);
}
