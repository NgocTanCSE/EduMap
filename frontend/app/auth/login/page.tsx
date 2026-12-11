"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect, useRef, useCallback, Suspense } from 'react';
import Link from 'next/link';
import { useRouter, useSearchParams } from 'next/navigation';
import { Loader2, ArrowRight, } from 'lucide-react';
import { authService } from '../../../src/services/auth.service';
import { configService } from '../../../src/services/config.service';
import { UserRole } from '@/src/types/auth-types';
import { EduMapLogo, EduMapWordmark } from '@/components/ui/Logo';
function GoogleLoginContent() {
    const router = useRouter();
    const searchParams = useSearchParams();
    const rawRedirect = searchParams.get('redirect') || '/map';

    const redirectUrl = /^\/(?![/\\])/.test(rawRedirect) ? rawRedirect : '/map';
    const [loading, setLoading] = useState(false);
    const [errorMessage, setErrorMessage] = useState('');
    const [email, setEmail] = useState('');
    const [password, setPassword] = useState('');
    const [credLoading, setCredLoading] = useState(false);
    const [requires2fa, setRequires2fa] = useState(false);
    const [twoFactorCode, setTwoFactorCode] = useState('');
    const [checking, setChecking] = useState(true);
    const [googleReady, setGoogleReady] = useState(false);
    const [devLoginEnabled, setDevLoginEnabled] = useState(false);
    const [devPassword, setDevPassword] = useState('');
    const [isEmbedded, setIsEmbedded] = useState(false);
    const skipGoogle = false;
    const googleButtonRef = useRef<HTMLDivElement>(null);
    useEffect(() => {
        if (authService.isLoggedIn()) {
            router.replace(redirectUrl);
        }
        else {
            setChecking(false);
        }
    }, [router, redirectUrl]);
    useEffect(() => {
        setIsEmbedded(window.self !== window.top);
    }, []);
    const openedRef = useRef(false);
    const openTopLevelTab = useCallback((force = false) => {
        if (openedRef.current && !force)
            return;
        openedRef.current = true;
        const popup = window.open(window.location.href, '_blank');
        if (!popup) {
            openedRef.current = false;
        }
    }, []);
    useEffect(() => {
        if (!isEmbedded)
            return;
        const onFirstInteraction = () => openTopLevelTab();
        document.addEventListener('click', onFirstInteraction, { capture: true, once: true });
        return () => {
            document.removeEventListener('click', onFirstInteraction, { capture: true });
        };
    }, [isEmbedded, openTopLevelTab]);
    useEffect(() => {
        if (typeof window === 'undefined')
            return;
        if (skipGoogle)
            return;
        let cancelled = false;
        async function init() {
            let clientId: string | undefined;
            try {
                const data = (await configService.get()) as { config?: { googleClientId?: string; devLoginEnabled?: boolean } };
                clientId = data?.config?.googleClientId;
                if (!cancelled && data?.config?.devLoginEnabled === true) {
                    setDevLoginEnabled(true);
                }
            }
            catch (err) {
                console.warn('Failed to load /api/config:', err);
            }
            if (!clientId) {
                if (!cancelled) {
                    setErrorMessage('Google OAuth chưa được cấu hình. Thiết lập secret GOOGLE_CLIENT_ID trong môi trường (host → Settings → Secrets).');
                }
                return;
            }
            const clientIdValue: string = clientId;
            const script = document.createElement('script');
            script.src = 'https://accounts.google.com/gsi/client';
            script.async = true;
            script.defer = true;
            script.onload = () => {
                try {
                    if (window.google?.accounts?.id) {
                        window.google.accounts.id.initialize({
                            client_id: clientIdValue,
                            callback: handleGoogleCredentialResponse,
                            auto_select: false,
                            cancel_on_tap_outside: true,
                        });
                        const el = googleButtonRef.current;
                        if (el) {
                            el.innerHTML = '';
                            const buttonWidth = Math.max(200, Math.min(320, window.innerWidth - 96));
                            window.google.accounts.id.renderButton(el, {
                                type: 'standard',
                                theme: 'outline',
                                size: 'large',
                                text: 'signin_with',
                                shape: 'rectangular',
                                logo_alignment: 'left',
                                locale: 'vi',
                                width: buttonWidth,
                            });
                        }
                        if (!cancelled)
                            setGoogleReady(true);
                    }
                }
                catch (err) {
                    console.warn('Google GIS init error:', err);
                    if (!cancelled)
                        setErrorMessage('Không thể khởi tạo Google Identity Services.');
                }
            };
            script.onerror = () => {
                if (!cancelled)
                    setErrorMessage('Không thể tải Google Identity Services script.');
            };
            document.body.appendChild(script);
        }
        init();
        return () => { cancelled = true; };
    }, []);
    const handleGoogleCredentialResponse = async (response: any) => {
        if (!response?.credential)
            return;
        setLoading(true);
        setErrorMessage('');
        try {
            await authService.loginWithGoogle({
                credential: response.credential,
                email: '',
                role: UserRole.STUDENT,
            });
            router.replace(redirectUrl);
        }
        catch (err: any) {
            setErrorMessage(err.message || 'Đăng nhập với Google thất bại.');
        }
        finally {
            setLoading(false);
        }
    };
    const handleCredentialLogin = async (e: React.FormEvent) => {
        e.preventDefault();
        setErrorMessage('');
        if (!email.trim() || !password) {
            setErrorMessage('Vui lòng nhập email và mật khẩu.');
            return;
        }
        setCredLoading(true);
        try {
            if (requires2fa) {
                await authService.verify2fa(email.trim(), password, twoFactorCode.trim());
                router.replace(redirectUrl);
                return;
            }
            const result: any = await authService.loginWithCredentials(email.trim(), password);
            if (result?.requires_2fa) {
                setRequires2fa(true);
                return;
            }
            router.replace(redirectUrl);
        }
        catch (err: any) {
            setErrorMessage(err?.message || 'Đăng nhập thất bại.');
        }
        finally {
            setCredLoading(false);
        }
    };

    const handleDevLogin = async () => {
        setErrorMessage('');
        if (!devPassword.trim()) {
            setErrorMessage('Nhập mã truy cập dev-login (DEV_USER_PASSWORD trên máy chủ).');
            return;
        }
        setLoading(true);
        try {
            await authService.devLogin(devPassword.trim());
            router.replace(redirectUrl);
        }
        catch (err: any) {
            setErrorMessage(err.message || 'Dev login thất bại.');
        }
        finally {
            setLoading(false);
        }
    };
    if (checking) {
        return (<div className="flex min-h-dvh w-full items-center justify-center bg-background">
        <div className="flex items-center gap-3 text-muted-foreground">
          <Loader2 className="w-6 h-6 animate-spin text-muted-foreground"/>
          <span>Đang kiểm tra trạng thái đăng nhập…</span>
        </div>
      </div>);
    }
    return (<div className="flex min-h-dvh w-full items-center justify-center bg-background px-4 py-12">
      <div className="absolute top-[-15%] left-[20%] w-[400px] h-[400px] bg-primary/5 rounded-full blur-[120px] pointer-events-none"/>
      <div className="absolute bottom-[-15%] right-[20%] w-[400px] h-[400px] bg-primary/5 rounded-full blur-[120px] pointer-events-none"/>

      <div className="w-full max-w-2xl relative z-10">
        <div className="bg-card border border-border rounded-lg p-6 sm:p-10 ">

          <div className="text-center mb-8">
            <div className="inline-flex items-center gap-3 px-4 py-2 rounded-full bg-secondary border border-border text-xs font-medium text-muted-foreground mb-4">
              <EduMapLogo className="h-4 w-4 text-foreground/70"/>
              <span>Hệ thống Bản đồ Giáo dục Thông minh EduMap</span>
            </div>

            <h1 className="text-2xl sm:text-3xl font-bold text-foreground mb-2">
              Đăng nhập EduMap
            </h1>
            {}
            {searchParams.get('registered') === '1' && (<p role="status" className="mx-auto mb-2 max-w-md rounded-lg border border-success/30 bg-success/10 px-3 py-2 text-xs text-foreground/80">
                Đăng ký thành công. Hãy đăng nhập bằng email và mật khẩu vừa tạo.
              </p>)}
            {searchParams.get('reset') === '1' && (<p role="status" className="mx-auto mb-2 max-w-md rounded-lg border border-success/30 bg-success/10 px-3 py-2 text-xs text-foreground/80">
                Đã đặt lại mật khẩu. Hãy đăng nhập bằng mật khẩu mới.
              </p>)}
            <p className="text-sm text-muted-foreground">
              Dùng email và mật khẩu, hoặc tiếp tục với Google.
            </p>
          </div>

          {errorMessage && (<div className="bg-destructive/10 border border-destructive/30 text-destructive p-3.5 rounded-xl mb-6 text-center text-xs font-semibold flex items-center justify-center gap-2">
              <span>{errorMessage}</span>
            </div>)}

          <form onSubmit={handleCredentialLogin} className="space-y-3">
            {requires2fa ? (
              <>
                <p className="rounded-xl border border-warning/30 bg-warning/10 px-3 py-2 text-xs text-foreground">
                  Tài khoản đã bật xác thực 2 bước. Nhập mã 6 số từ ứng dụng xác thực.
                </p>
                <label className="block space-y-1.5">
                  <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Mã xác thực</span>
                  <input value={twoFactorCode} onChange={(e) => setTwoFactorCode(e.target.value)} inputMode="numeric" autoComplete="one-time-code" placeholder="123456" className="form-input text-base tracking-[0.4em] sm:text-sm" />
                </label>
              </>
            ) : (
              <>
                <label className="block space-y-1.5">
                  <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Email</span>
                  <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" placeholder="ban@truong.edu.vn" className="form-input text-base sm:text-sm" />
                </label>
                <label className="block space-y-1.5">
                  <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Mật khẩu</span>
                  <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" placeholder="••••••••" className="form-input text-base sm:text-sm" />
                </label>
              </>
            )}
            <button type="submit" disabled={credLoading} className="inline-flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-primary text-sm font-bold text-primary-foreground transition-all hover:bg-primary/90 active:scale-[0.98] disabled:opacity-50">
              {credLoading ? (<Loader2 className="h-4 w-4 animate-spin" />) : (<ArrowRight className="h-4 w-4" />)}
              {requires2fa ? "Xác nhận mã 2FA" : "Đăng nhập"}
            </button>
            <div className="flex items-center justify-between text-[11px] text-muted-foreground">
              <Link href="/auth/forgot-password" className="hover:text-foreground hover:underline">Quên mật khẩu?</Link>
              <Link href="/auth/register" className="hover:text-foreground hover:underline">Chưa có tài khoản?</Link>
            </div>
            <p className="text-center text-[11px] text-muted-foreground">
              Khi đăng nhập, bạn đồng ý với{" "}
              <Link href="/privacy" className="text-primary hover:underline">chính sách quyền riêng tư</Link>.
            </p>
          </form>

          <div className="my-5 flex items-center gap-3 text-[10px] font-bold uppercase tracking-widest text-muted-foreground/60">
            <span className="h-px flex-1 bg-border" />
            hoặc
            <span className="h-px flex-1 bg-border" />
          </div>

          <div className="space-y-4">

            {!googleReady && (<p className="text-center text-xs text-muted-foreground">
                {errorMessage ? 'Google chưa sẵn sàng.' : 'Đang tải nút đăng nhập Google…'}
              </p>)}

            {loading && (<p className="text-center text-xs text-muted-foreground flex items-center justify-center gap-2">
                <Loader2 className="w-4 h-4 animate-spin"/>
                Đang đăng nhập…
              </p>)}

            <p className="text-center text-[11px] text-muted-foreground">
              Tài khoản mới mặc định là <span className="text-foreground font-medium">Học sinh</span>. Vai trò khác do quản trị viên cấp.
            </p>

            {errorMessage && !googleReady && (<div className="text-center text-[11px] text-muted-foreground">
                Kiểm tra secret <code className="bg-muted/50 px-1.5 py-0.5 rounded">GOOGLE_CLIENT_ID</code>{' '}
                trên host và Authorized JavaScript origins trong Google Cloud Console.
              </div>)}

            <div ref={googleButtonRef} id="google-signin-button" className="w-full min-h-[44px] flex items-center justify-center"/>

            {isEmbedded && (<div className="rounded-xl border border-warning/30 bg-warning/10 p-4">
                <p className="text-sm font-semibold text-foreground">
                  Tab mới sẽ tự mở khi bạn bấm vào trang
                </p>
                <p className="mt-1 text-xs leading-relaxed text-muted-foreground">
                  Khung nhúng (iframe) của bên thứ ba thường chặn cửa sổ popup của Google, nên nút Google
                  có thể không phản hồi ở đây. Tab EduMap vừa mở chính là phiên bản đăng
                  nhập bình thường.
                </p>
                <button type="button" onClick={() => openTopLevelTab(true)} className="mt-3 inline-flex w-full items-center justify-center gap-2 rounded-lg bg-primary px-4 py-2.5 text-xs font-bold text-primary-foreground transition-colors hover:bg-primary/90">
                  Mở EduMap trong tab mới
                  <ArrowRight className="h-3.5 w-3.5"/>
                </button>
              </div>)}

            {}
            {devLoginEnabled && (<div className="border-t border-border pt-4 mt-2 space-y-2">
              <label className="block space-y-1.5">
                <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Mã truy cập dev</span>
                <input type="password" value={devPassword} onChange={(e: React.ChangeEvent<HTMLInputElement>) => setDevPassword(e.target.value)} autoComplete="off" placeholder="DEV_USER_PASSWORD" className="form-input text-base sm:text-sm"/>
              </label>
              <button type="button" onClick={handleDevLogin} disabled={loading} className="w-full flex items-center justify-center gap-2 border border-border bg-card hover:bg-muted text-foreground font-semibold py-3 px-4 rounded-xl text-sm transition-all active:scale-[0.98] disabled:opacity-50">
                {loading ? (<Loader2 className="w-4 h-4 animate-spin"/>) : (<ArrowRight className="w-4 h-4"/>)}
                <span>Đăng nhập nhanh (chỉ khi phát triển)</span>
              </button>
            </div>)}
          </div>

        </div>
      </div>
    </div>);
}
export default function LoginPage() {
    return (<Suspense fallback={null}>
      <GoogleLoginContent />
    </Suspense>);
}

declare global {
  interface Window {
    google?: any;
  }
}
