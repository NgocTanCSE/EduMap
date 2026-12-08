"use client";
import React, { useState } from 'react';
import Link from 'next/link';
import { Mail, ArrowLeft, Loader2, CheckCircle2 } from 'lucide-react';
import { authService } from '../../../src/services/auth.service';
export default function ForgotPasswordPage() {
    const [email, setEmail] = useState('');
    const [isLoading, setIsLoading] = useState(false);
    const [result, setResult] = useState<{ message?: string; mail_sent?: boolean; reset_token?: string | null } | null>(null);
    const [error, setError] = useState('');
    const handleSubmit = async (e: React.FormEvent) => {
        e.preventDefault();
        setIsLoading(true);
        setError('');
        try {
            // Backend trả `mail_sent:false` khi container chưa cấu hình SMTP — khi đó
            // KHÔNG được nói "đã gửi email" (§40.11). Hiện đúng thông điệp backend.
            const response = await authService.forgotPassword(email);
            setResult(response ?? { message: 'Đã ghi nhận yêu cầu đặt lại mật khẩu.' });
        }
        catch (err) {
            setError('Lỗi kết nối server.');
        }
        finally {
            setIsLoading(false);
        }
    };
    if (result) {
        return (<div className="min-h-screen bg-background flex items-center justify-center p-4">
        <div className="max-w-md w-full bg-card/50 border border-border rounded-xl p-8 text-center ">
          <div className={`w-16 h-16 rounded-full flex items-center justify-center mx-auto mb-6 ${result.mail_sent ? "bg-success/15" : "bg-warning/15"}`}>
            <CheckCircle2 className={`w-8 h-8 ${result.mail_sent ? "text-success" : "text-warning"}`}/>
          </div>
          <h1 className="text-2xl font-bold mb-2">{result.mail_sent ? "Kiểm tra email của bạn" : "Chưa gửi được email"}</h1>
          <p className="text-muted-foreground/70 mb-4 leading-relaxed">
            {result.message || (result.mail_sent
                ? `Chúng tôi đã gửi hướng dẫn đặt lại mật khẩu đến ${email}.`
                : "Hệ thống chưa cấu hình dịch vụ gửi email.")}
          </p>
          {result.reset_token && (<div className="mb-8 rounded-xl border border-border bg-background p-3 text-left">
              <p className="text-[11px] font-semibold uppercase tracking-wide text-muted-foreground/70">Mã đặt lại (chế độ dev)</p>
              <code className="mt-1 block break-all font-mono text-xs text-foreground">{result.reset_token}</code>
              <Link href={`/auth/reset-password?token=${encodeURIComponent(result.reset_token)}`} className="mt-2 inline-block text-xs font-semibold text-primary hover:underline">
                Mở trang đặt lại mật khẩu
              </Link>
            </div>)}
          <Link href="/auth/login">
            <button className="w-full h-12 rounded-xl bg-primary text-primary-foreground font-bold hover:bg-primary/80 transition-all">
              Quay lại đăng nhập
            </button>
          </Link>
        </div>
      </div>);
    }
    return (<div className="min-h-screen bg-background flex items-center justify-center p-4">
      <div className="max-w-md w-full bg-card/50 border border-border rounded-xl p-8 ">
        <Link href="/auth/login" className="inline-flex items-center gap-2 text-muted-foreground/60 hover:text-foreground transition-colors mb-8 text-sm group">
          <ArrowLeft className="w-4 h-4 group-hover:-translate-x-1 transition-transform"/>
          Quay lại
        </Link>

        <h1 className="text-3xl font-semibold mb-2 tracking-tight">Quên mật khẩu?</h1>
        <p className="text-muted-foreground/65 mb-8 text-sm">
          Nhập email của bạn và chúng tôi sẽ gửi liên kết để đặt lại mật khẩu.
        </p>

        <form onSubmit={handleSubmit} className="space-y-6">
          <div className="space-y-2">
            <label className="text-xs font-bold text-muted-foreground/60 uppercase tracking-widest px-1">Email hệ thống</label>
            <div className="relative group">
              <Mail className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground/20 group-focus-within:text-foreground transition-colors"/>
              <input type="email" required value={email} onChange={(e) => setEmail(e.target.value)} placeholder="name@example.com" className="w-full h-14 bg-card/20 border border-border rounded-lg pl-12 pr-4 text-foreground focus:outline-none focus:border-primary focus:bg-card/20 transition-all"/>
            </div>
          </div>

          {error && (<div className="p-4 rounded-xl bg-destructive/10 border border-destructive/20 text-destructive text-xs font-medium">
              {error}
            </div>)}

          <button type="submit" disabled={isLoading} className="w-full h-14 bg-primary hover:bg-primary text-primary-foreground rounded-lg font-bold shadow-lg  transition-all active:scale-[0.98] flex items-center justify-center gap-3 disabled:opacity-50 disabled:cursor-not-allowed">
            {isLoading ? (<Loader2 className="w-5 h-5 animate-spin"/>) : ('Gửi yêu cầu')}
          </button>
        </form>
      </div>
    </div>);
}
