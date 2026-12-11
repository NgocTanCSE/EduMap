"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect, useState } from 'react';
import MediaImage from "@/components/ui/MediaImage";

import { Users, Share2, ShieldCheck, MessageCircle, Loader2, CheckCircle2, Copy, X } from 'lucide-react';
import { donateService, DonationCampaign } from '../../../../src/services/donate.service';
import { useAuth } from '@/src/contexts/AuthContext';
import { toast } from "@/src/lib/toast";
import Thumb from '@/components/ui/Thumb';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import { Checkbox } from '@/components/ui/checkbox';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
export default function DonationDetailPage({ params }: {
    params: {
        id: string;
    };
}) {
    const campaignId = params.id;
    const [campaign, setCampaign] = useState<DonationCampaign | null>(null);
    const [donors, setDonors] = useState<any[]>([]);
    const [loading, setLoading] = useState(true);
    const [submitting, setSubmitting] = useState(false);
    const [customAmount, setCustomAmount] = useState('');
    const [isAnonymous, setIsAnonymous] = useState(false);
    const [receipt, setReceipt] = useState<{
        code: string;
        amount: number;
        campaignTitle: string;
    } | null>(null);
    const { isLoggedIn } = useAuth();

    const shareCampaign = async () => {
        const url = typeof window === "undefined" ? "" : window.location.href;
        const title = campaign?.title || "Chiến dịch quyên góp EduMap";
        try {
            if (typeof navigator !== "undefined" && navigator.share) {
                await navigator.share({ title, url });
                return;
            }
            await navigator.clipboard.writeText(url);
            toast.success("Đã sao chép liên kết chiến dịch.");
        }
        catch {

        }
    };
    useEffect(() => {
        if (campaignId) {
            fetchData();
        }
    }, [campaignId]);
    const fetchData = async () => {
        try {
            setLoading(true);
            const [campaignData, donorsData] = await Promise.all([
                donateService.getCampaignById(campaignId),
                donateService.getDonorsByCampaignId(campaignId),
            ]);
            setCampaign(campaignData);
            setDonors(donorsData);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải thông tin chiến dịch');
        }
        finally {
            setLoading(false);
        }
    };
    const handleDonation = async (amountToDonate?: number) => {
        const amount = amountToDonate || Number(customAmount.replace(/[^0-9]/g, ''));
        if (!amount || amount <= 0) {
            toast.error('Vui lòng nhập số tiền quyên góp hợp lệ');
            return;
        }
        if (!isLoggedIn) {
            toast.error('Vui lòng đăng nhập để quyên góp.');
            window.location.href = `/auth/login?redirect=${encodeURIComponent(`/donate/campaign/${campaignId}`)}`;
            return;
        }
        try {
            setSubmitting(true);
            // Prefer a real VNPay URL when the server has it configured; the
            // donation is only confirmed after VNPay redirects back with a
            // valid signature. Without a gateway, record an honest pending
            // commitment (never auto-confirmed).
            try {
                const { paymentUrl } = await donateService.getPaymentUrl(amount, `Ung ho ${campaignId}`);
                window.location.href = paymentUrl;
                return;
            }
            catch {
                // Gateway not configured — fall through to pending commitment.
            }
            const result = await donateService.processDonation(campaignId, amount, isAnonymous);
            const receiptCode = result.receipt_code
                || `EDU-${(result.transaction_id || '').replace(/[^0-9A-Za-z]/g, '').slice(-8).toUpperCase()}`;
            setReceipt({
                code: receiptCode,
                amount,
                campaignTitle: result.campaign?.title || campaign?.title || 'chiến dịch',
            });
            toast.success('Đã ghi nhận cam kết quyên góp. Khoản đóng góp sẽ được cộng sau khi thanh toán được xác nhận.');
            fetchData();
            setCustomAmount('');
        }
        catch (error: any) {
            toast.error(error.message || 'Có lỗi xảy ra trong quá trình quyên góp');
        }
        finally {
            setSubmitting(false);
        }
    };
    if (loading) {
        return (<div className="min-h-dvh bg-background flex items-center justify-center">
        <Loader2 className="w-10 h-10 text-muted-foreground animate-spin"/>
      </div>);
    }
    if (!campaign) {
        return (<div className="min-h-dvh bg-background text-foreground flex flex-col items-center justify-center p-8 text-center">
        <h1 className="text-2xl font-semibold mb-4">404</h1>
        <p className="text-muted-foreground/60 mb-8">Không tìm thấy chiến dịch quyên góp này.</p>
        <button onClick={() => (window.location.href = '/map?tool=donate')} className="px-6 py-2.5 rounded-full bg-primary font-medium hover:bg-primary/80">
          Quay lại danh sách
        </button>
      </div>);
    }
    const currentAmount = Number(campaign.current_amount) || 0;
    const targetAmount = Number(campaign.target_amount) || 0;
    const progress = targetAmount > 0 ? Math.min(100, Math.round((currentAmount / targetAmount) * 100)) : 0;
    const formatVnd = (value: number) => `${Number(value || 0).toLocaleString('vi-VN')} VNĐ`;
    const copyReceipt = async (code: string) => {
        try {
            if (navigator.clipboard?.writeText) {
                await navigator.clipboard.writeText(code);
                toast.success('Đã sao chép mã biên nhận.');
                return;
            }
            throw new Error('clipboard unavailable');
        }
        catch {
            toast.info(`Mã biên nhận của bạn: ${code}`);
        }
    };
    const formattedEndDate = campaign.end_date
        ? new Date(campaign.end_date).toLocaleDateString('vi-VN')
        : 'Không giới hạn';
    const formatTimeAgo = (dateString: string) => {
        const date = new Date(dateString);
        const now = new Date();
        const diffInMinutes = Math.floor((now.getTime() - date.getTime()) / 60000);
        if (diffInMinutes < 1)
            return 'Vừa xong';
        if (diffInMinutes < 60)
            return `${diffInMinutes} phút trước`;
        const diffInHours = Math.floor(diffInMinutes / 60);
        if (diffInHours < 24)
            return `${diffInHours} giờ trước`;
        return date.toLocaleDateString('vi-VN');
    };
    return (<div className="min-h-dvh bg-background text-foreground py-8">
      <div className="w-full mx-auto grid grid-cols-1 lg:grid-cols-3 gap-6 lg:gap-10">
        <div className="lg:col-span-2 space-y-8">
          <div className="rounded-xl overflow-hidden border border-border aspect-video relative">
            <Thumb src={undefined} alt={campaign.title} aspect="16/10"/>
            <div className="absolute bottom-6 left-6 right-6">
              <span className={`px-3 py-1 rounded-full text-[10px] font-bold mb-3 inline-block ${campaign.status === 'active' ? 'bg-accent text-accent-foreground' : 'bg-destructive text-destructive-foreground'}`}>
                {campaign.status === 'active' ? 'ĐANG DIỄN RA' : 'ĐÃ KẾT THÚC'}
              </span>
              <h1 className="text-2xl font-semibold text-foreground">{campaign.title}</h1>
            </div>
          </div>

          <div className="prose prose-invert max-w-none">
            <h2 className="text-xl font-semibold">Về chiến dịch này</h2>
            <p className="text-foreground/60 leading-relaxed">
              {campaign.description || 'Chưa có mô tả chi tiết cho chiến dịch này.'}
            </p>
          </div>

          <Card>
            <CardHeader>
              <CardTitle className="text-base flex items-center gap-2">
                <Users className="w-5 h-5 text-muted-foreground"/>
                Người đóng góp gần đây ({donors.length})
              </CardTitle>
            </CardHeader>
            <CardContent className="space-y-3">
              {donors.length > 0 ? (donors.map(donation => (<div key={donation.id} className="flex justify-between items-center p-4 rounded-xl bg-card border border-border">
                    <div className="flex items-center gap-4">
                      <div className="w-10 h-10 rounded-full overflow-hidden bg-secondary flex items-center justify-center">
                        <MediaImage src={donation.donor?.avatar_url} alt={donation.donor?.fullName || donation.donor?.full_name || "Nhà hảo tâm"} kind="avatar" className="w-full h-full"/>
                      </div>
                      <div>
                        <p className="text-sm font-medium">{donation.donor?.fullName || 'Nhà hảo tâm ẩn danh'}</p>
                        <p className="text-[10px] text-muted-foreground/60">
                          {formatTimeAgo(donation.created_at)}
                        </p>
                      </div>
                    </div>
                    <p className="text-sm font-medium text-foreground/70">
                      {Number(donation.amount).toLocaleString()} VNĐ
                    </p>
                  </div>))) : (<p className="text-center text-muted-foreground/60 py-4 text-sm">
                  Chưa có lượt đóng góp nào. Hãy là người đầu tiên!
                </p>)}
            </CardContent>
          </Card>
        </div>

        <div className="space-y-6">
          {receipt && (
          <div className="space-y-6 rounded-xl border border-border bg-card p-6">
            <div className="space-y-3">
              <div className="flex items-start gap-3">
                <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-success/15">
                  <CheckCircle2 className="h-5 w-5 text-success"/>
                </div>
                <div className="min-w-0">
                  <h2 className="text-base font-bold">Đã ghi nhận cam kết quyên góp</h2>
                  <p className="text-[11px] text-muted-foreground">
                    Khoản đóng góp ở trạng thái <span className="font-semibold text-foreground">chờ xác nhận</span> —
                    tiến độ chiến dịch chưa cộng cho tới khi thanh toán được đối soát.
                  </p>
                </div>
                <button type="button" onClick={() => setReceipt(null)} aria-label="Đóng xác nhận" className="ml-auto rounded-lg p-1.5 text-muted-foreground/60 transition-colors hover:bg-foreground/5 hover:text-foreground">
                  <X className="h-4 w-4"/>
                </button>
              </div>

              <dl className="space-y-2 rounded-lg border border-border bg-background p-4 text-sm">
                <div className="flex items-center justify-between gap-4">
                  <dt className="text-muted-foreground">Mã biên nhận</dt>
                  <dd className="font-mono font-bold text-foreground">{receipt.code}</dd>
                </div>
                <div className="flex items-center justify-between gap-4">
                  <dt className="text-muted-foreground">Số tiền</dt>
                  <dd className="font-mono font-bold text-primary">{formatVnd(receipt.amount)}</dd>
                </div>
                <div className="flex items-start justify-between gap-4">
                  <dt className="shrink-0 text-muted-foreground">Chiến dịch</dt>
                  <dd className="text-right font-medium">{receipt.campaignTitle}</dd>
                </div>
              </dl>

              <div className="flex gap-2">
                <button type="button" onClick={() => copyReceipt(receipt.code)} className="inline-flex flex-1 items-center justify-center gap-2 rounded-lg bg-primary py-2.5 text-xs font-bold text-primary-foreground transition-colors hover:bg-primary/80">
                  <Copy className="h-3.5 w-3.5"/> Sao chép mã
                </button>
                <button type="button" onClick={() => setReceipt(null)} className="flex-1 rounded-lg border border-border py-2.5 text-xs font-bold transition-colors hover:bg-foreground/5">
                  Đóng
                </button>
              </div>
            </div>
          </div>
          )}

          <Card className="p-6 sticky top-8">
            <div className="space-y-6">
              <div>
                <div className="flex justify-between items-end mb-2">
                  <span className="text-3xl font-bold">
                    {(currentAmount / 1000000).toFixed(1)}tr
                  </span>
                  {targetAmount > 0 ? (
                    <span className="text-sm text-muted-foreground/60">
                      Mục tiêu: {(targetAmount / 1000000).toFixed(1)}tr
                    </span>
                  ) : (
                    <span className="text-sm text-muted-foreground/60">Chưa đặt mục tiêu</span>
                  )}
                </div>
                {targetAmount > 0 ? (
                  <>
                    <div className="h-4 w-full bg-foreground/10 rounded-full overflow-hidden mt-2">
                      <div className="h-full bg-primary rounded-full transition-all" style={{ width: `${progress}%` }}/>
                    </div>
                    <div className="flex justify-between mt-2">
                      <span className="text-[10px] text-foreground/70 font-bold uppercase tracking-wider">
                        {progress}% hoàn thành
                      </span>
                      <span className="text-[10px] text-muted-foreground/60">
                        {donors.length} lượt đóng góp
                      </span>
                    </div>
                  </>
                ) : (
                  <div className="flex justify-between mt-2">
                    <span className="text-[10px] text-foreground/70 font-bold uppercase tracking-wider">
                      Chưa đặt mục tiêu · Đã nhận {formatVnd(currentAmount)}
                    </span>
                    <span className="text-[10px] text-muted-foreground/60">
                      {donors.length} lượt đóng góp
                    </span>
                  </div>
                )}
              </div>

              <div className="grid grid-cols-3 gap-2">
                {[100000, 500000, 1000000].map(val => (<button key={val} onClick={() => handleDonation(val)} disabled={submitting || campaign.status !== 'active'} className="py-3 rounded-xl border border-border hover:border-foreground/20 transition-colors text-xs font-bold disabled:opacity-50">
                    {(val / 1000).toLocaleString()}k
                  </button>))}
              </div>

              <div className="space-y-2">
                <input type="text" value={customAmount} onChange={e => setCustomAmount(e.target.value)} placeholder="Số tiền khác (VNĐ)..." className="w-full bg-card border border-border rounded-xl py-3 px-4 text-base sm:text-sm focus:border-primary outline-none text-foreground"/>
                <label className="flex items-center gap-2 cursor-pointer">
                  <Checkbox checked={isAnonymous} onCheckedChange={(v) => setIsAnonymous(v)} className="bg-card"/>
                  <span className="text-[10px] text-muted-foreground/65">
                    Quyên góp ẩn danh
                  </span>
                </label>
              </div>

              <button onClick={() => handleDonation()} disabled={submitting || campaign.status !== 'active'} className="w-full py-4 rounded-xl bg-primary hover:bg-primary/80 text-primary-foreground font-bold transition-colors disabled:bg-card disabled:text-muted-foreground/60 flex items-center justify-center gap-2">
                {submitting && <Loader2 className="w-4 h-4 animate-spin"/>}
                {campaign.status === 'active' ? 'QUYÊN GÓP NGAY' : 'CHIẾN DỊCH ĐÃ ĐÓNG'}
              </button>

              <div className="flex items-center gap-2 justify-center text-[10px] text-muted-foreground/60 pt-2 border-t border-border">
                <ShieldCheck className="w-3 h-3"/>
                <span>Giao dịch bảo mật bởi EduMap Secure</span>
              </div>
            </div>

            <div className="mt-8 pt-8 border-t border-border space-y-4">
              <div className="flex items-center justify-between text-xs">
                <span className="text-muted-foreground/60">Hạn chót:</span>
                <span className="font-medium">{formattedEndDate}</span>
              </div>
              <div className="flex gap-2">
                <button onClick={shareCampaign} className="flex-1 py-3 rounded-xl bg-card border border-border text-xs font-bold flex items-center justify-center gap-2 hover:bg-muted transition-colors">
                  <Share2 className="w-4 h-4"/> Chia sẻ
                </button>
                <BookmarkButton targetType="donate_campaign" targetId={campaign.id} size="sm"/>
                <a href="#binh-luan" aria-label="Xem bình luận và cập nhật chiến dịch" title="Bình luận" className="w-12 h-12 rounded-xl bg-card border border-border flex items-center justify-center hover:bg-muted transition-colors">
                  <MessageCircle className="w-4 h-4"/>
                </a>
              </div>
            </div>
          </Card>
        </div>
      </div>
    </div>);
}
