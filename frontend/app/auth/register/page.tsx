"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { ArrowRight, Loader2 } from "lucide-react";
import { EduMapLogo } from "@/components/ui/Logo";
import { UserRole } from "@/src/types/auth-types";

const API = "/api/auth/register";

export default function RegisterPage() {
    const router = useRouter();
    const [form, setForm] = useState({ full_name: "", email: "", password: "", confirm: "" });
    const [error, setError] = useState("");
    const [loading, setLoading] = useState(false);

    const submit = async (e: FormEvent) => {
        e.preventDefault();
        setError("");
        if (!form.full_name.trim() || !form.email.trim() || !form.password) {
            setError("Vui lòng nhập đầy đủ họ tên, email và mật khẩu.");
            return;
        }
        if (form.password.length < 6) {
            setError("Mật khẩu phải có ít nhất 6 ký tự.");
            return;
        }
        if (form.password !== form.confirm) {
            setError("Mật khẩu xác nhận không khớp.");
            return;
        }
        setLoading(true);
        try {
            const res = await fetch(API, {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({
                    email: form.email.trim(),
                    password: form.password,
                    full_name: form.full_name.trim(),
                    role: UserRole.STUDENT,
                }),
            });
            const data = await res.json().catch(() => null);
            if (!res.ok) {
                throw new Error((data as any)?.message || "Đăng ký thất bại.");
            }
            router.replace("/auth/login?registered=1");
        }
        catch (err: any) {
            setError(err?.message || "Đăng ký thất bại.");
        }
        finally {
            setLoading(false);
        }
    };

    return (
        <div className="min-h-dvh w-full flex items-center justify-center bg-background px-4 py-12">
            <div className="w-full max-w-md">
                <div className="bg-card border border-border rounded-[22px] p-6 sm:p-8 shadow-orvel">
                    <div className="text-center mb-6">
                        <div className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full bg-secondary border border-border text-[11px] font-medium text-muted-foreground mb-4">
                            <EduMapLogo className="h-4 w-4 text-foreground/70" />
                            <span>EduMap</span>
                        </div>
                        <h1 className="text-2xl font-bold text-foreground">Tạo tài khoản</h1>
                        <p className="mt-1.5 text-sm text-muted-foreground">
                            Tài khoản mới mặc định là Học sinh. Vai trò khác do quản trị viên cấp.
                        </p>
                    </div>

                    {error && (
                        <p className="mb-4 rounded-xl border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive">
                            {error}
                        </p>
                    )}

                    <form onSubmit={submit} className="space-y-3">
                        <label className="block space-y-1.5">
                            <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Họ và tên</span>
                            <input value={form.full_name} onChange={(e) => setForm({ ...form, full_name: e.target.value })} autoComplete="name" placeholder="Nguyễn Văn A" className="form-input text-base sm:text-sm" />
                        </label>
                        <label className="block space-y-1.5">
                            <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Email</span>
                            <input type="email" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} autoComplete="email" placeholder="ban@truong.edu.vn" className="form-input text-base sm:text-sm" />
                        </label>
                        <label className="block space-y-1.5">
                            <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Mật khẩu</span>
                            <input type="password" value={form.password} onChange={(e) => setForm({ ...form, password: e.target.value })} autoComplete="new-password" placeholder="Ít nhất 6 ký tự" className="form-input text-base sm:text-sm" />
                        </label>
                        <label className="block space-y-1.5">
                            <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Nhập lại mật khẩu</span>
                            <input type="password" value={form.confirm} onChange={(e) => setForm({ ...form, confirm: e.target.value })} autoComplete="new-password" placeholder="••••••••" className="form-input text-base sm:text-sm" />
                        </label>
                        <button type="submit" disabled={loading} className="inline-flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-primary text-sm font-bold text-primary-foreground transition-all hover:bg-primary/90 active:scale-[0.98] disabled:opacity-50">
                            {loading ? <Loader2 className="h-4 w-4 animate-spin" /> : <ArrowRight className="h-4 w-4" />}
                            Đăng ký
                        </button>
                    </form>

                    <p className="mt-4 text-center text-[11px] text-muted-foreground">
                        Đã có tài khoản?{" "}
                        <Link href="/auth/login" className="font-semibold text-foreground/70 hover:text-foreground hover:underline">Đăng nhập</Link>
                    </p>
                </div>
            </div>
        </div>
    );
}
