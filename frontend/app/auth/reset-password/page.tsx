"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { Suspense, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { KeyRound, ArrowLeft, Loader2, CheckCircle2 } from "lucide-react";
import { authService } from "@/src/services/auth.service";

function ResetPasswordForm() {
    const router = useRouter();
    const params = useSearchParams();
    const [token, setToken] = useState("");
    const [password, setPassword] = useState("");
    const [confirm, setConfirm] = useState("");
    const [isLoading, setIsLoading] = useState(false);
    const [done, setDone] = useState(false);
    const [error, setError] = useState("");

    useEffect(() => {
        setToken(params.get("token") || "");
    }, [params]);

    const handleSubmit = async (e: React.FormEvent) => {
        e.preventDefault();
        setError("");
        if (!token.trim()) {
            setError("Thiếu mã đặt lại mật khẩu.");
            return;
        }
        if (password.length < 6) {
            setError("Mật khẩu cần tối thiểu 6 ký tự.");
            return;
        }
        if (password !== confirm) {
            setError("Mật khẩu nhập lại không khớp.");
            return;
        }
        setIsLoading(true);
        try {
            await authService.resetPassword(token.trim(), password);
            setDone(true);

            setTimeout(() => router.push("/auth/login?reset=1"), 2200);
        } catch (err: any) {
            setError(err?.message || "Đặt lại mật khẩu thất bại.");
        } finally {
            setIsLoading(false);
        }
    };

    if (done) {
        return (
            <div className="flex min-h-dvh items-center justify-center bg-background p-4">
                <div className="w-full max-w-md rounded-2xl border border-border bg-card p-8 text-center">
                    <div className="mx-auto mb-6 flex h-16 w-16 items-center justify-center rounded-full bg-success/15">
                        <CheckCircle2 className="h-8 w-8 text-success" />
                    </div>
                    <h1 className="mb-2 text-2xl font-bold">Đã đặt lại mật khẩu</h1>
                    <p className="mb-6 text-sm leading-relaxed text-muted-foreground/70">
                        Bạn có thể đăng nhập bằng mật khẩu mới. Đang chuyển về trang đăng nhập…
                    </p>
                    <Link
                        href="/auth/login"
                        className="inline-flex h-11 w-full items-center justify-center rounded-xl bg-primary font-bold text-primary-foreground transition-colors hover:bg-primary/85"
                    >
                        Đăng nhập ngay
                    </Link>
                </div>
            </div>
        );
    }

    return (
        <div className="flex min-h-dvh items-center justify-center bg-background p-4">
            <div className="w-full max-w-md rounded-2xl border border-border bg-card p-8">
                <Link
                    href="/auth/login"
                    className="group mb-8 inline-flex items-center gap-2 text-sm text-muted-foreground/70 transition-colors hover:text-foreground"
                >
                    <ArrowLeft className="h-4 w-4 transition-transform group-hover:-translate-x-1" />
                    Quay lại đăng nhập
                </Link>
                <div className="mb-6 flex items-center gap-3">
                    <div className="flex h-11 w-11 items-center justify-center rounded-xl bg-secondary">
                        <KeyRound className="h-5 w-5 text-foreground/70" />
                    </div>
                    <h1 className="text-2xl font-semibold tracking-tight">Đặt lại mật khẩu</h1>
                </div>

                <form onSubmit={handleSubmit} className="space-y-4">
                    <div>
                        <label htmlFor="reset-token" className="mb-1.5 block text-xs font-medium text-muted-foreground/80">
                            Mã đặt lại
                        </label>
                        <input
                            id="reset-token"
                            type="text"
                            value={token}
                            onChange={(e) => setToken(e.target.value)}
                            placeholder="Dán mã nhận được từ quản trị viên"
                            autoComplete="one-time-code"
                            className="form-input"
                        />
                    </div>
                    <div>
                        <label htmlFor="reset-password" className="mb-1.5 block text-xs font-medium text-muted-foreground/80">
                            Mật khẩu mới
                        </label>
                        <input
                            id="reset-password"
                            type="password"
                            value={password}
                            onChange={(e) => setPassword(e.target.value)}
                            placeholder="Tối thiểu 6 ký tự"
                            autoComplete="new-password"
                            className="form-input"
                        />
                    </div>
                    <div>
                        <label htmlFor="reset-confirm" className="mb-1.5 block text-xs font-medium text-muted-foreground/80">
                            Nhập lại mật khẩu
                        </label>
                        <input
                            id="reset-confirm"
                            type="password"
                            value={confirm}
                            onChange={(e) => setConfirm(e.target.value)}
                            placeholder="Nhập lại mật khẩu mới"
                            autoComplete="new-password"
                            className="form-input"
                        />
                    </div>

                    {error && (
                        <p role="alert" className="rounded-lg border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive">
                            {error}
                        </p>
                    )}

                    <button
                        type="submit"
                        disabled={isLoading}
                        className="flex h-12 w-full items-center justify-center gap-2 rounded-xl bg-primary font-bold text-primary-foreground transition-colors hover:bg-primary/85 disabled:opacity-60"
                    >
                        {isLoading ? <Loader2 className="h-4 w-4 animate-spin" /> : <KeyRound className="h-4 w-4" />}
                        {isLoading ? "Đang lưu…" : "Đặt lại mật khẩu"}
                    </button>
                </form>
            </div>
        </div>
    );
}

export default function ResetPasswordPage() {
    return (
        <Suspense fallback={<div className="flex min-h-dvh items-center justify-center bg-background"><Loader2 className="h-6 w-6 animate-spin text-muted-foreground" /></div>}>
            <ResetPasswordForm />
        </Suspense>
    );
}
